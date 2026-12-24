import fs from "fs";
import path from "path";
import zlib from "zlib";
import { compile, createFileManager } from "@noir-lang/noir_wasm";
import { Noir } from "@noir-lang/noir_js";
import { UltraHonkBackend, Barretenberg, Fr } from "@aztec/bb.js";

const projectRoot = path.resolve("..").replace(/\\/g, "/");
const targetDir = path.join(projectRoot, "target");
fs.mkdirSync(targetDir, { recursive: true });

console.log("=== [1/6] Compiling optimized D:\\PTA-ZK\\src\\main.nr with @noir-lang/noir_wasm ===");
const fm = createFileManager(projectRoot);
const compiled = await compile(fm);
const program = compiled.program;
const artifactPath = path.join(targetDir, "pta_zk.json");
fs.writeFileSync(artifactPath, JSON.stringify(program));

const bcBuf = Buffer.from(program.bytecode, "base64");
const rawBc = zlib.gunzipSync(bcBuf);
console.log(
  `[OK] ACIR JSON: ${(fs.statSync(artifactPath).size / 1024).toFixed(1)} KB | ` +
  `Gzipped bytecode: ${(bcBuf.length / 1024).toFixed(1)} KB | ` +
  `Uncompressed ACIR: ${(rawBc.length / 1024).toFixed(1)} KB`
);

const OFFSET = 100_000_000;
const ALLOWED_RADII = [2500, 3500, 4500, 5500, 6500];
const R0 = 500;

function isPrime(n) {
  if (n < 2) return false;
  if (n % 2 === 0) return n === 2;
  for (let f = 3; f * f <= n; f += 2) if (n % f === 0) return false;
  return true;
}
function factorPair(n) {
  if (n % 2 === 0) return [2, n / 2];
  for (let f = 3; f * f <= n; f += 2) if (n % f === 0) return [f, n / f];
  return [1, n];
}

// Measure exact UltraHonk gate count & compute Pedersen commitments, then free temp Barretenberg
const bb = await Barretenberg.new({ threads: 1 });
try {
  const sizes = await bb.acirGetCircuitSizes(rawBc, false, false);
  console.log(`[CIRCUIT SIZE] UltraHonk total gates = ${sizes.total} | subgroup = ${sizes.subgroup}`);
} catch (e) {
  console.log(`[CIRCUIT SIZE] (skipped direct query: ${e.message})`);
}

async function pedersenHashFields(nums) {
  const frs = nums.map((x) => new Fr(BigInt(x)));
  const h = await bb.pedersenHash(frs, 0);
  return h.toString();
}

async function buildInputs(n, pattern, wordSalt = 12345n, invSalt = 67890n) {
  const centers_shifted = Array.from({ length: 100 }, () => [OFFSET, OFFSET, OFFSET]);
  const orientations = Array.from({ length: 100 }, () => [0, 0, 0]);
  const types = Array(100).fill(0);
  const is_active = Array(100).fill(false);

  let curX = OFFSET;
  let d = 0;
  for (let i = 0; i < n; i++) {
    is_active[i] = true;
    types[i] = pattern[i % pattern.length];
    orientations[i] = i % 2 === 0 ? [0, 0, 1] : [0, 1, 0];
    if (i > 0) {
      const step = ALLOWED_RADII[types[i - 1]] + ALLOWED_RADII[types[i]] - 3 * R0;
      curX += step;
      d += step;
    }
    centers_shifted[i] = [curX, OFFSET, OFFSET];
  }

  const s = 2 * (n - 1);
  let ps = s;
  while (!isPrime(ps)) ps--;
  const s_gap_a = Array(15).fill(0);
  const s_gap_b = Array(15).fill(0);
  for (let k = 0; k < 15; k++) {
    const cand = ps + k + 1;
    if (cand <= s) {
      const [a, b] = factorPair(cand);
      s_gap_a[k] = a;
      s_gap_b[k] = b;
    }
  }

  let pd = d;
  while (!isPrime(pd)) pd++;
  const d_gap_a = Array(160).fill(0);
  const d_gap_b = Array(160).fill(0);
  for (let k = 0; k < 160; k++) {
    const cand = d + k;
    if (cand < pd) {
      const [a, b] = factorPair(cand);
      d_gap_a[k] = a;
      d_gap_b[k] = b;
    }
  }

  const word_commit = await pedersenHashFields([n, wordSalt, ...types]);
  const inv_commit = await pedersenHashFields([ps, pd, BigInt(ps) * BigInt(pd), invSalt]);

  return {
    inputs: {
      word_commit,
      inv_commit,
      centers_shifted,
      orientations,
      types,
      is_active,
      n,
      ps,
      pd,
      s_gap_a,
      s_gap_b,
      d_gap_a,
      d_gap_b,
      word_salt: wordSalt.toString(),
      inv_salt: invSalt.toString(),
    },
    meta: { n, s, ps, d, pd },
  };
}

const w15 = await buildInputs(15, [0, 1, 2, 3, 4, 4, 3, 2, 1, 0]);
const w100 = await buildInputs(100, [0, 1, 2, 3, 4, 4, 3, 2, 1, 0]);
const badCompositeInvCommit = await pedersenHashFields([w15.meta.ps, 105021, BigInt(w15.meta.ps) * 105021n, 67890n]);
await bb.destroy();

const noir = new Noir(program);

console.log("\n=== [2/6] Executing Noir Circuit (n=15) ===");
const t15 = performance.now();
await noir.execute(w15.inputs);
console.log(`[OK] n=15 Witness in ${(performance.now() - t15).toFixed(0)} ms (s=${w15.meta.s}, ps=${w15.meta.ps}, d=${w15.meta.d}, pd=${w15.meta.pd})`);

console.log("\n=== [3/6] Executing Full-Capacity Noir Circuit (n=100) ===");
const t100 = performance.now();
const { witness: witness100 } = await noir.execute(w100.inputs);
console.log(`[OK] n=100 Witness in ${(performance.now() - t100).toFixed(0)} ms (s=${w100.meta.s}, ps=${w100.meta.ps}, d=${w100.meta.d}, pd=${w100.meta.pd})`);

console.log("\n=== [4/6] Testing 3 Adversarial Forgery Attacks Against Compiled ACIR ===");
async function expectReject(label, mutated) {
  try {
    await noir.execute(mutated);
    throw new Error(`SECURITY FAILURE: ${label} was accepted!`);
  } catch (err) {
    if (err.message.startsWith("SECURITY FAILURE")) throw err;
    console.log(`[PROVEN REJECTED] ${label}: ${err.message.split("\n")[0]}`);
  }
}

const atk1 = structuredClone(w15.inputs);
atk1.is_active[1] = false; atk1.is_active[15] = true;
await expectReject("Attack 1 (non-contiguous is_active)", atk1);

const atk2 = structuredClone(w15.inputs);
atk2.centers_shifted[1] = [OFFSET, OFFSET, OFFSET + 4500];
await expectReject("Attack 2 (unlinked tori along d_0)", atk2);

const atk3 = structuredClone(w15.inputs);
atk3.pd = 105021; // composite = 3 * 35007
atk3.inv_commit = badCompositeInvCommit;
await expectReject("Attack 3 (composite pd=105021 forgery)", atk3);

console.log("\n=== [5/6] Generating Real UltraHonk Cryptographic Proof for Full n=100 ===");
const backend = new UltraHonkBackend(program.bytecode, { threads: 1 });
const tProve0 = performance.now();
const proofData = await backend.generateProof(witness100);
const proveMs = (performance.now() - tProve0).toFixed(0);

fs.writeFileSync(path.join(targetDir, "pta_ultrahonk.proof"), Buffer.from(proofData.proof));
fs.writeFileSync(path.join(targetDir, "pta_public_inputs.json"), JSON.stringify(proofData.publicInputs, null, 2));
console.log(`[PROVE OK (n=100)] Time: ${proveMs} ms | Proof size: ${proofData.proof.length} bytes | Public inputs: ${proofData.publicInputs.length}`);

console.log("\n=== [6/6] Verifying Real UltraHonk Proof + Tamper Test ===");
const tVer0 = performance.now();
const isValid = await backend.verifyProof(proofData);
const verMs = (performance.now() - tVer0).toFixed(0);
console.log(`[VERIFY RESULT] UltraHonk verifyProof = ${isValid} (in ${verMs} ms)`);
if (!isValid) throw new Error("UltraHonk proof verification failed!");

const tampered = {
  proof: Uint8Array.from(proofData.proof),
  publicInputs: proofData.publicInputs,
};
tampered.proof[10] ^= 0xff;
const isTamperedValid = await backend.verifyProof(tampered);
console.log(`[TAMPER TEST] Flipped 1 byte in proof -> verifyProof = ${isTamperedValid} (expected false)`);
if (isTamperedValid) throw new Error("Tampered proof should have failed!");

await backend.destroy();
process.exit(0);