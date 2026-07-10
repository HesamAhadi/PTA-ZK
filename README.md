```markdown
# PTA-ZK: Zero-Knowledge Proof for Polynomial Tangle Algebra Embeddings

[![Noir](https://img.shields.io/badge/Noir-1.0.0--beta.22-blue)](https://noir-lang.org)
[![License](https://img.shields.io/badge/License-MIT-green)](LICENSE)

This repository contains the **Noir** implementation of a zk‑SNARK circuit that proves knowledge of a valid geometric embedding of a **Polynomial Tangle Algebra (PTA)** word.  
The circuit hides the number of tori, the word itself, and the spatial coordinates; the only public information is a single integer \(N = p_s \cdot p_d\).

## Features

- Full constraint enforcement for:
  - Hopf linking (exact distance, axis orthogonality, translation orthogonality)
  - Disjointness of non-consecutive tori (with 64‑bit inequality gadgets)
  - Graph invariants: sum of degrees \(s\) and weighted diameter \(d\)
  - Prime-table lookup to verify \(p_s,p_d\)
- Hidden torus count \(n\) using per‑torus activation flags
- Configurable maximum number of tori (\(N_{\max}=100\))
- Ready for proof generation once Noir supports the `nargo prove` command

## Structure

```
pta_zk/
├── Nargo.toml          # Project configuration
├── src/
│   ├── main.nr         # Main circuit (parameterised by MAX_N)
│   └── primes.nr       # Precomputed prime table (1000 primes)
└── README.md
```

## Quick Start

1. Install Noir ≥ 0.19 (https://noir-lang.org)
2. Clone this repository:
   ```bash
   git clone git@github.com:HesamAhadi/PTA-ZK.git
   cd PTA-ZK
   ```
3. Run the test suite:
   ```bash
   nargo test
   ```
4. Compile the full circuit (100 tori):
   ```bash
   nargo compile
   ```

## Performance (estimated)

- R1CS constraints: ~350,000
- Proving time: 1–2 minutes
- Proof size: ~512 bytes
- Verification time: <10 ms

## Citation

If you use this code in your research, please cite:

```
@misc{ahadi2025pta,
  author = {Hesamodin Ahadi},
  title = {A Zero-Knowledge Proof of Valid Polynomial Tangle Algebra Embeddings via Graph Invariants},
  year = {2025},
  howpublished = {\url{https://github.com/HesamAhadi/PTA-ZK}}
}
```

## License

This project is licensed under the MIT License – see the [LICENSE](LICENSE) file for details.
```
