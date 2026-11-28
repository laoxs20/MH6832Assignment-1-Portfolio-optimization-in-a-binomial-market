# MH6832 Assignment 1 — Portfolio optimization in a binomial market

Three reinforcement-learning experiments compare weekly portfolio choices on the same finite wealth grid. All prices and returns are synthetic.

## Setup

Install **R 4.3.1** (the version used for the report). All three scripts use base R. No packages, market data or API keys are required. Use a terminal where `Rscript --version` works. On Windows, if needed, run this PowerShell command first, adjusting the R installation path:

```powershell
$env:Path = (Join-Path 'C:\Program Files\R\R-4.3.1' 'bin') + ';' + $env:Path
```

Clone the repository and enter its root:

```sh
git clone https://github.com/laoxs20/MH6832Assignment-1-Portfolio-optimization-in-a-binomial-market.git mh6832-hw1
cd mh6832-hw1
```

Alternatively, download the repository ZIP, extract it, and open a terminal in the folder containing this README and the three R scripts.

## Run and verify

Run any one command from the repository root. Each script creates `results/` and computes everything it needs, including any benchmark. Keep all three scripts together.

| Task | Exact command | Output in `results/` |
| --- | --- | --- |
| 1. Synchronous value iteration from zero | `Rscript --vanilla task1_value_iteration.R` | Figure 1: `value_iteration.pdf`, `figure1.csv` |
| 2. Exact policy evaluation and greedy improvement | `Rscript --vanilla task2_policy_iteration.R` | Figure 2: `policy_iteration.pdf`, `figure2.csv`. Table 1: `table1.csv`. All rounds: `policy_rounds.csv` |
| 3. First-visit MC with exploring starts (ES) and two fixed exploration rates | `Rscript --vanilla task3_monte_carlo.R` | Figure 3: `exploration_sensitivity.pdf`, `figure3.csv`. Table 2: `table2.csv`. Also `pilot.csv` and `mc_final_policies.csv` |

**Task 1.** Figure 1 starts at zero. At sweep 325, the maximum update is below `1e-10`, the value at wealth 26 is **11.9612590484**, and the greedy portfolio is **B**.

**Task 2.** Rounded values at wealth 26 in rounds 0–3 are **7.284544, 11.515469, 11.928717, 11.961259**. The maximum absolute difference from Task 1 is **1.30e-9** across the grid. Both methods give the same final actions.

**Task 3.** The figure uses episodes 100, 300, 1,000, 3,000, 7,500 and 15,000. The gap is the Task 2 benchmark minus the exact value of each frozen policy at wealth 26. Check the CSVs against the following rounded values.

| Method | Gap at 100 | Gap at 15,000 | Greedy action at 100 / 15,000 |
| --- | ---: | ---: | --- |
| ES | 1.378224 | 0.782901 | B / S |
| Fixed ε = 0.10 | 3.670596 | 1.635230 | B / B |
| Fixed ε = 0.30 | 4.164843 | 3.708826 | B / B |

| Fresh test, 3,000 episodes each | Lower exit | Upper exit | Mean weeks |
| --- | ---: | ---: | ---: |
| ES | 0.2167 | 0.7833 | 34.563 |
| Fixed ε = 0.30 | 0.2683 | 0.7317 | 19.077 |

## Experiment settings

- Stocks 1–10 independently move by ±20% each week, with up probability `0.520 + 0.012*(i-1)`. S invests $10 in stock 1, B invests $2 in each stock and G invests $25 in stock 10. The balance earns zero.
- Wealth starts at 26 on the grid 20–33. Unrounded wealth below 20 or at least 34 ends the episode. Inside the band, round down. Even the exit trade earns `1 - exp(-0.045 * unrounded_wealth)`. Weekly discount is 0.96.
- Tasks 1–2 enumerate all 1,024 return vectors. Task 2 starts with S at every wealth, solves each policy's linear system and retains the incumbent within a tie tolerance of `1e-12`.
- Each MC run starts with fresh zero estimates and uses the first menu action (S, B, G in order) to break ties. ES draws uniformly from all 37 feasible starting pairs, then acts greedily. The ε runs start at wealth 26 and explore from the first action. Each week samples ten independent stock moves. A pair is updated once per episode, using its first visit. Training, pilot and test episodes all run to exit.
- Pilot seed **2605144** uses 500 uniform-action episodes starting from 26. Training seeds are **2605145** (ES), **2605146** (ε = 0.10) and **2605147** (ε = 0.30). Test seeds are **2605148** (ES) and **2605149** (ε = 0.30). Exact checkpoint evaluations and fresh ε-policy tests retain exploration.
