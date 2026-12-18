[![CI](https://github.com/aswiniquant/ocaml-market-maker/actions/workflows/ci.yml/badge.svg)](https://github.com/aswiniquant/ocaml-market-maker/actions/workflows/ci.yml)

# `ocaml-market-maker`

Institutional-grade optimal market-making library, numerical PDE/ODE solver, and Monte Carlo backtester in OCaml implementing **Avellaneda–Stoikov (AS)** quoting and **Guéant–Lehalle–Tapia (GLT)** HJB optimal market making.

---

![Market-Making Regime & Latency Benchmarks](docs/assets/mm_regime_benchmarks.png)

| Regime / Stress Test | Best Strategy | Mean PnL | Sharpe | Markout Alpha |
| --- | --- | --- | --- | --- |
| Calm / Poisson (1A) | GLT (Pade expm) | `62.57` | `10.276` | `0.64267` |
| Calm / Hawkes (1B) | AS Approximation | `556.90` | `34.445` | `0.64578` |
| High-Vol / Inventory (2) | Naive Symmetric (`0.2`) | `116.65` | `8.156` | `0.20037` |
| Latency Sweep `0.000 -> 0.050` (3) | AS at `0.050` | `273.18` | `9.897` | `0.59205` |

<details>
<summary>Monte Carlo snapshot (<code>dune exec ocaml-market-maker -- --trials 2000 --seed 42 --all-regimes</code>)</summary>

```text
Regime 1A (Poisson, latency=0.0100): GLT Mean PnL=62.5719 (Sharpe=10.276), AS=60.2302 (6.7280)
Regime 1B (Hawkes,  latency=0.0100): AS  Mean PnL=556.9008 (Sharpe=34.445), GLT=522.4980 (28.667)
Regime 2  (High-Vol, Q=4):          Naive Mean PnL=116.6473 (Sharpe=8.156), GLT=78.2325 (3.200)
Regime 3  (delta_tau 0.000->0.050): GLT 421.3381->123.9748 | AS 409.5305->273.1777
```

</details>

---

## Highlights

* **Cole–Hopf Linearization & `[6/6]` Scaling-and-Squaring Padé Solver:** Reformulates the GLT HJB system into a linear ODE system $\dot{\mathbf{v}}(\tau) = \mathbf{M}\mathbf{v}(\tau)$ solved via `expm_pade6` (`solve_at` / `solve`) alongside an RK4 reference solver.
* **Numerical & Domain Hardening:** Enforces strict finite/non-negative domain invariants (`invalid_arg`) and uses `Float.log1p` for small-argument stability in `Theory` and `Glt_solver`.
* **Competing-Risks Event Simulation & Markout Analytics:** Simulates Poisson and Hawkes arrival processes with cancel latency $\Delta \tau$ and computes post-fill markout alpha (`mean_realized_spread`), PnL statistics, Sharpe ratio, and inventory drawdowns.
* **Strict Interfaces, Tests & CI:** Clean Dune layout (`lib/`, `bin/`, `test/`, `docs/`) with `.mli` signatures, `alcotest` verification, and GitHub Actions CI.
* **HJB Generator Residual Verification:** `alcotest` suite checks centered finite-difference time derivatives against the linearized HJB operator ( $\dot{\mathbf{v}}(\tau) = \mathbf{M}\mathbf{v}(\tau)$ ) at interior nodes.

---

## Quickstart

```bash
opam exec -- dune build --profile=dev
opam exec -- dune runtest
opam exec -- dune exec ocaml-market-maker -- --trials 2000 --seed 42 --all-regimes

```

---

## Snapshot: GLT (Padé expm) vs. AS Approximation (`2000` trials)

| Regime | Strategy | Mean PnL | Std | Sharpe | Avg Fills | Markout Alpha |
| --- | --- | --- | --- | --- | --- | --- |
| High-Vol / Tight Cap (`sigma=3.0, Q=4`) | **GLT (Pade expm)** | 78.2325 | 24.4499 | 3.200 | 159.60 | 0.51835 |
| High-Vol / Tight Cap (`sigma=3.0, Q=4`) | **AS Approximation** | 65.5816 | 23.4292 | 2.799 | 134.84 | 0.54259 |
| Zero-Latency Hawkes (`delta_tau=0.000`) | **GLT (Pade expm)** | 421.3381 | 34.3057 | 12.282 | 653.11 | 0.64549 |
| Zero-Latency Hawkes (`delta_tau=0.000`) | **AS Approximation** | 409.5305 | 36.0477 | 11.361 | 637.29 | 0.64601 |

---

## Key Findings & Documentation

* **Theory & Derivations:** See [docs/THEORY.md](docs/THEORY.md) , including AS spread non-monotonicity in $\gamma$ and Hawkes excitation / latency dynamics.
* **Multi-Regime Benchmarks:** See [docs/BENCHMARKS.md](docs/BENCHMARKS.md) for full tables across calm (`Poisson` and `Hawkes`), high-volatility/inventory-constrained (`sigma=3.0, A=30, Q=4, terminal_penalty=0.50`), and latency-stress regimes (`delta_tau` from `0.000` to `0.050`).
* In the high-volatility, inventory-constrained regime (`sigma=3.0, A=30, Q=4, pen=0.50`), **GLT (Pade expm)** outperforms **AS Approximation** on both Mean PnL (`78.2325` vs. `65.5816`) and Sharpe (`3.200` vs. `2.799`).
* Increasing cancel latency $\Delta \tau$ from `0.000` to `0.050` under Hawkes clustering reduces GLT average fills from `653.11` to `261.18` and markout alpha from `0.64549` to `0.48913`.

---
