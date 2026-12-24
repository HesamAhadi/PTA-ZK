# PTA-ZK (Hardened Pure-Field Edition)

Zero-Knowledge Proof of Valid Polynomial Tangle Algebra (PTA) 3D Embeddings in **Noir** + **UltraHonk (`@aztec/bb.js`)**.

## Security & Geometric Upgrades
1. **Closed Critical Soundness Holes**: Enforced `n >= 3`, contiguous `is_active`, canonical inactive padding, deterministic radii $R_t = 2500 + 1000\,t$, and the missing 4th orthogonality constraint $(p_{j+1}-p_j) \cdot d_j = 0$.
2. **Fixed 3D Geometry & $n \le 10$ Impossibility**: Updated Hopf link distance to $L_{j,j+1} = R_j + R_{j+1} - 3 r_0$ with $R_{\min} = 2500 > 4 r_0 = 2000$, guaranteeing clearance $\ge r_0$ and full satisfiability up to $N_{\max} = 100$.
3. **41x Smaller ACIR**: Reformulated all 4,851 disjointness checks, division-free composite gap witnesses, and deterministic Miller-Rabin (`{2, 7, 61}`) in pure BN254 `Field` arithmetic (`867.8 KB` ACIR JSON vs. `35.98 MB` prior).
4. **Full Zero-Knowledge**: Replaced easily-factored public `N = ps * pd` with salted Pedersen commitments (`word_commit`, `inv_commit`).

## Measured End-to-End Benchmarks (Full Capacity `n = 100`, Single-Thread WASM)
- **Compiler / Backend:** `@noir-lang/noir_wasm@1.0.0-beta.3` + `@aztec/bb.js@0.82.2` (UltraHonk)
- **ACIR Artifact:** `867.8 KB` (`459.5 KB` gzipped bytecode)
- **Witness Generation (`n = 100`):** `1,289 ms`
- **UltraHonk Proof (`n = 100`):** `38,219 ms` | Proof size: `14,080 bytes` | Public inputs: `2`
- **UltraHonk Verification:** `8,574 ms` (`verifyProof = true`; 1-byte tamper test -> `false`)

## Quick Start (Windows / Linux / macOS via Node.js)
```powershell
cd prover
npm install
node run_pta_proof.mjs
```
