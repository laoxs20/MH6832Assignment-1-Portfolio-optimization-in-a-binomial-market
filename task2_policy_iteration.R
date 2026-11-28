# Exact policy evaluation, greedy improvement and a cross-check against Task 1.
source("task1_value_iteration.R")

policy_probabilities <- function(market, greedy, epsilon = 0) {
  pi <- epsilon * market$feasible / rowSums(market$feasible)
  index <- cbind(seq_len(market$m), greedy)
  pi[index] <- pi[index] + 1 - epsilon
  pi
}

evaluate_policy <- function(market, pi) {
  P_pi <- matrix(0, market$m, market$m)
  for (a in seq_len(market$n_actions)) {
    P_pi <- P_pi + pi[, a] * market$P[, , a]
  }
  r_pi <- rowSums(pi * market$r)
  drop(solve(diag(market$m) - market$gamma * P_pi, r_pi))
}

policy_iteration <- function(market, tie_tol = 1e-12) {
  policy <- rep(1L, market$m)  # S is feasible at every wealth.
  rounds <- list()
  values <- numeric()
  repeat {
    rounds[[length(rounds) + 1L]] <- policy
    value <- evaluate_policy(market, policy_probabilities(market, policy))
    values <- c(values, value[market$start])
    q <- action_values(market, value)
    best <- max.col(q, ties.method = "first")
    s <- seq_len(market$m)
    # Retain the incumbent whenever its advantage loss is within tolerance.
    change <- q[cbind(s, best)] - q[cbind(s, policy)] > tie_tol
    if (!any(change)) break
    policy[change] <- best[change]
  }
  list(value = value, policy = policy, rounds = rounds, history = values)
}

if (sys.nframe() == 0L) {
  market <- build_market()
  fit <- policy_iteration(market)
  vi <- value_iteration(market)
  difference <- max(abs(vi$value - fit$value))
  residual <- max(abs(apply(action_values(market, fit$value), 1L, max) - fit$value))
  stopifnot(difference < 2.5e-9, residual < 1e-12)
  rounds <- seq_along(fit$history) - 1L
  write.csv(data.frame(round = rounds, value_at_x0 = fit$history),
            file.path(output_dir(), "figure2.csv"), row.names = FALSE)
  full_policy <- data.frame(wealth = market$grid)
  for (i in seq_along(rounds)) {
    full_policy[[paste0("round_", rounds[i])]] <- market$names[fit$rounds[[i]]]
  }
  write.csv(full_policy, file.path(output_dir(), "policy_rounds.csv"), row.names = FALSE)
  s <- match(c(20L, 26L, 29L, 31L, 33L), market$grid)
  table1 <- data.frame(wealth = market$grid[s], initial = market$names[fit$rounds[[1]][s]],
                       first = market$names[fit$rounds[[2]][s]],
                       final = market$names[fit$policy[s]])
  write.csv(table1, file.path(output_dir(), "table1.csv"), row.names = FALSE)
  start_figure("policy_iteration.pdf", height = 1.85, width = 3.2)
  plot(rounds, fit$history, type = "o", pch = 16, lwd = 2, col = "#165682",
       xaxt = "n", xlab = "Policy round j", ylab = "Value at wealth 26")
  axis(1, at = rounds)
  invisible(dev.off())
  cat(sprintf("Task 2: benchmark %.10f; VI max error %.3g; optimality residual %.3g; different actions %d\n",
              fit$value[market$start], difference, residual, sum(vi$policy != fit$policy)))
  print(table1, row.names = FALSE)
}
