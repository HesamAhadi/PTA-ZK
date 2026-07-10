```markdown
# PTA-ZK

A **zk‑SNARK circuit in Noir** that proves knowledge of a valid Polynomial Tangle Algebra (PTA) embedding without revealing the number of tori, the word itself, or the spatial coordinates. The only public information is \(N = p_s \cdot p_d\) (the product of two primes derived from the graph invariants).

## Quick start

1. Install Noir ≥ 0.19 – [noir-lang.org](https://noir-lang.org)
2. Clone and test:
   ```bash
   git clone git@github.com:HesamAhadi/PTA-ZK.git
   cd PTA-ZK
   nargo test
   ```
3. Compile the full circuit (up to 100 tori):
   ```bash
   nargo compile
   ```

## Estimated performance

| Metric            | Value        |
|-------------------|--------------|
| R1CS constraints  | ~350 000     |
| Proving time      | 1–2 minutes  |
| Proof size        | ~512 bytes   |
| Verification time | < 10 ms      |

## License

MIT – see `LICENSE`.
```
