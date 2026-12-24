# PTA-ZK (Hardened Edition)

Zero-Knowledge Proof of Valid Polynomial Tangle Algebra (PTA) 3D Embeddings in **Noir**.

## Security & Geometric Upgrades
1. **Closed Critical Soundness Holes**:
   - Enforced `n >= 3`, contiguous `is_active`, canonical inactive padding, and deterministic derivation of `radii` from constrained `types`.
   - Added missing 4th orthogonality constraint `(p_{j+1} - p_j) . d_j == 0` to prevent unlinked-tori forgeries.
2. **Fixed 3D Geometry & $n \le 10$ Impossibility**:
   - Updated Hopf link distance to $L_{j,j+1} = R_j + R_{j+1} - 3 r_0$ with $R_{\min} = 2500 > 4 r_0 = 2000$, guaranteeing both non-intersecting Hopf links (clearance $\ge r_0$) and full satisfiability for arbitrary words up to $N_{\max} = 100$.
3. **Removed ~315,000 Redundant Constraints**:
   - Replaced manual 64-bit bit-decomposition arrays (`nonconsecutive_diff_bits`) with Noir's native checked `u64` comparisons.
4. **Removed the `7919` Prime Table Cap & Fixed Privacy**:
   - Replaced static 1000-prime lookup table with in-circuit deterministic Miller-Rabin (`{2, 7, 61}`, exact up to $4.75 \times 10^9$) + composite gap witnesses.
   - Replaced easily-factored public `N = ps * pd` with Pedersen commitments (`word_commit`, `inv_commit`) for full zero-knowledge.

## Quick Start
```powershell
nargo test
nargo compile
```