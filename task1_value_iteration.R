# Common market, exact one-week law and synchronous value iteration (base R).
# Run from the repository root. Sourcing this file only defines functions.
build_market <- function() {
  grid <- 20:33
  high <- 34L
  prob_up <- 0.520 + 0.012 * (0:9)
  holdings <- rbind(S = c(10, rep(0, 9)), B = rep(2, 10),
                    G = c(rep(0, 9), 25))
  feasible <- outer(grid, rowSums(holdings), ">=")
  m <- length(grid)
  n_actions <- nrow(holdings)

  # Column i of up records whether stock i rose in each of 2^10 outcomes.
  outcomes <- 0:(2^length(prob_up) - 1L)
  bits <- 2^(seq_along(prob_up) - 1L)
  up <- outer(outcomes, bits, function(k, bit) (k %/% bit) %% 2L)
  probability <- apply(up, 1L, function(u) prod(ifelse(u == 1, prob_up, 1 - prob_up)))
  # Each invested dollar earns +1 or -1 fifth of a dollar. Integer arithmetic
  # avoids rounding a payoff just below a grid boundary on either code path.
  gain_fifths <- (2L * up - 1L) %*% t(holdings)
  reward <- array(0, c(m, n_actions, length(outcomes)))
  next_state <- array(0L, dim(reward))
  P <- array(0, c(m, m, n_actions))
  r <- matrix(0, m, n_actions)
  for (a in seq_len(n_actions)) {
    for (s in seq_len(m)) {
      y5 <- 5L * grid[s] + gain_fifths[, a]
      dest <- pmax(0L, pmin(m + 1L, y5 %/% 5L - grid[1L] + 1L))
      next_state[s, a, ] <- dest
      reward[s, a, ] <- -expm1(-0.045 * y5 / 5)
      r[s, a] <- sum(probability * reward[s, a, ])
      for (j in seq_len(m)) P[s, j, a] <- sum(probability[dest == j])
    }
  }
  stopifnot(abs(sum(probability) - 1) < 1e-12, all(rowSums(feasible) > 0))
  list(grid = grid, high = high, start = match(26L, grid), m = m,
       n_actions = n_actions, names = rownames(holdings), feasible = feasible,
       holdings = holdings, p = prob_up, bits = bits, gamma = 0.96,
       next_state = next_state, reward = reward, P = P, r = r)
}

action_values <- function(market, value) {
  q <- market$r
  for (a in seq_len(market$n_actions)) {
    q[, a] <- q[, a] + market$gamma * drop(market$P[, , a] %*% value)
  }
  q[!market$feasible] <- -Inf
  q
}

value_iteration <- function(market, eta = 1e-10) {
  value <- numeric(market$m)
  history <- value[market$start]
  repeat {
    q <- action_values(market, value)
    next_value <- apply(q, 1L, max)
    delta <- max(abs(next_value - value))
    value <- next_value
    history <- c(history, value[market$start])
    if (delta <= eta) break
  }
  policy <- max.col(action_values(market, value), ties.method = "first")
  list(value = value, policy = policy, history = history, delta = delta)
}

output_dir <- function() {
  dir.create("results", showWarnings = FALSE)
  "results"
}

start_figure <- function(file, height = 1.85, width = 6.1) {
  pdf(file.path(output_dir(), file), width = width, height = height,
      pointsize = 9, family = "Helvetica", useDingbats = FALSE)
  par(mar = c(2.9, 3.7, 0.5, 0.7), mgp = c(1.7, 0.48, 0), tcl = -0.22,
      las = 1, bty = "l", col.axis = "#404955", fg = "#404955")
}

if (sys.nframe() == 0L) {
  market <- build_market()
  fit <- value_iteration(market)
  sweeps <- seq_along(fit$history) - 1L
  write.csv(data.frame(sweep = sweeps, value_at_x0 = fit$history),
            file.path(output_dir(), "figure1.csv"), row.names = FALSE)
  start_figure("value_iteration.pdf")
  plot(sweeps, fit$history, type = "l", lwd = 2, col = "#165682",
       xlab = "Sweep k", ylab = "Value at wealth 26")
  points(tail(sweeps, 1), tail(fit$history, 1), pch = 16, col = "#165682")
  invisible(dev.off())
  cat(sprintf("Task 1: %d sweeps; last change %.3g; value %.10f; portfolio %s\n",
              tail(sweeps, 1), fit$delta, fit$value[market$start],
              market$names[fit$policy[market$start]]))
}
