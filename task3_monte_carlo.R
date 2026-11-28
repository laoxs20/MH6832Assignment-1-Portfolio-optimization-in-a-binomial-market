# First-visit MC control. The known-law solver is used only for benchmarking
# and for evaluating frozen policies at the reporting checkpoints.
source("task2_policy_iteration.R")

make_week_sampler <- function(market, block_size = 2048L) {
  # Each week uses ten independent Bernoulli stock draws. Buffering weeks
  # reduces RNG calls; each simulated trade consumes exactly one fresh week.
  buffer <- integer()
  cursor <- 0L
  function() {
    if (cursor >= length(buffer)) {
      u <- matrix(runif(block_size * length(market$p)), nrow = block_size)
      up <- sweep(u, 2L, market$p, "<")
      buffer <<- 1L + as.integer(up %*% market$bits)
      cursor <<- 0L
    }
    cursor <<- cursor + 1L
    buffer[cursor]
  }
}

simulate_episode <- function(market, greedy, epsilon, s, first_action,
                             actions, draw_week) {
  pair <- integer(64L)
  rewards <- numeric(64L)
  weeks <- 0L
  repeat {
    if (weeks == 0L && !is.null(first_action)) {
      a <- first_action
    } else if (epsilon > 0 && runif(1L) < epsilon) {
      choices <- actions[[s]]
      a <- choices[sample.int(length(choices), 1L)]
    } else {
      a <- greedy[s]
    }
    weeks <- weeks + 1L
    if (weeks > length(pair)) {
      length(pair) <- 2L * length(pair)
      length(rewards) <- length(pair)
    }
    outcome <- draw_week()
    pair[weeks] <- s + (a - 1L) * market$m
    rewards[weeks] <- market$reward[s, a, outcome]
    s <- market$next_state[s, a, outcome]
    if (s == 0L || s > market$m) break
  }
  list(pair = pair[seq_len(weeks)], reward = rewards[seq_len(weeks)],
       weeks = weeks, high = s > market$m)
}

train_control <- function(market, exploring_starts, epsilon, seed, checkpoints,
                          benchmark, actions) {
  set.seed(seed)
  draw_week <- make_week_sampler(market)
  feasible_pairs <- which(market$feasible, arr.ind = TRUE)
  q <- matrix(0, market$m, market$n_actions)
  q[!market$feasible] <- -Inf
  visits <- matrix(0L, market$m, market$n_actions)
  greedy <- rep(1L, market$m)
  records <- list()
  for (n in seq_len(max(checkpoints))) {
    s <- market$start
    first_action <- NULL
    if (exploring_starts) {
      pair <- feasible_pairs[sample.int(nrow(feasible_pairs), 1L), ]
      s <- pair[1L]
      first_action <- pair[2L]
    }
    ep <- simulate_episode(market, greedy, epsilon, s, first_action, actions, draw_week)
    discounted <- numeric(ep$weeks)
    g <- 0
    for (t in rev(seq_len(ep$weeks))) {
      g <- ep$reward[t] + market$gamma * g
      discounted[t] <- g
    }
    # duplicated scans forward, so each pair receives only its first return.
    first <- !duplicated(ep$pair)
    pairs <- ep$pair[first]
    visits[pairs] <- visits[pairs] + 1L
    q[pairs] <- q[pairs] + (discounted[first] - q[pairs]) / visits[pairs]
    states <- unique((pairs - 1L) %% market$m + 1L)
    greedy[states] <- max.col(q[states, , drop = FALSE], ties.method = "first")

    if (n %in% checkpoints) {
      pi <- policy_probabilities(market, greedy, epsilon)
      v <- evaluate_policy(market, pi)[market$start]
      records[[length(records) + 1L]] <- data.frame(
        episodes = n, value = v, gap = benchmark - v,
        greedy_at_x0 = market$names[greedy[market$start]])
    }
  }
  list(greedy = greedy, records = do.call(rbind, records))
}

sample_exits <- function(market, greedy, epsilon, seed, n, actions) {
  set.seed(seed)
  draw_week <- make_week_sampler(market)
  high <- logical(n)
  weeks <- integer(n)
  for (i in seq_len(n)) {
    ep <- simulate_episode(market, greedy, epsilon, market$start, NULL, actions, draw_week)
    weeks[i] <- ep$weeks
    high[i] <- ep$high
  }
  data.frame(episodes = n, low = mean(!high), high = mean(high),
             mean_weeks = mean(weeks), p95_weeks = unname(quantile(weeks, .95, type = 1)))
}

if (sys.nframe() == 0L) {
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  market <- build_market()
  actions <- lapply(seq_len(market$m), function(s) which(market$feasible[s, ]))
  benchmark <- policy_iteration(market)$value[market$start]
  pilot <- sample_exits(market, rep(1L, market$m), 1, 2605144, 500L, actions)
  write.csv(pilot, file.path(output_dir(), "pilot.csv"), row.names = FALSE)
  print(pilot, row.names = FALSE)

  checkpoints <- c(100L, 300L, 1000L, 3000L, 7500L, 15000L)
  labels <- c("Exploring starts", "eps = 0.10", "eps = 0.30")
  eps <- c(0, .10, .30)
  seeds <- c(2605145L, 2605146L, 2605147L)
  fits <- vector("list", length(eps))
  for (i in seq_along(eps)) {
    fits[[i]] <- train_control(market, i == 1L, eps[i], seeds[i],
                               checkpoints, benchmark, actions)
    cat(sprintf("%s completed: final gap %.6f\n", labels[i], tail(fits[[i]]$records$gap, 1)))
  }
  history <- do.call(rbind, lapply(seq_along(eps), function(i) {
    data.frame(method = labels[i], fits[[i]]$records)
  }))
  write.csv(history, file.path(output_dir(), "figure3.csv"), row.names = FALSE)
  policies <- data.frame(wealth = market$grid,
                         ES = market$names[fits[[1]]$greedy],
                         eps10 = market$names[fits[[2]]$greedy],
                         eps30 = market$names[fits[[3]]$greedy])
  write.csv(policies, file.path(output_dir(), "mc_final_policies.csv"), row.names = FALSE)

  start_figure("exploration_sensitivity.pdf", height = 2.9)
  par(mar = c(3.1, 3.7, 0.6, 0.7))
  cols <- c("#14597C", "#AC4B16", "#007766")
  plot(range(checkpoints), c(0, max(history$gap) * 1.28), type = "n", log = "x",
       xaxt = "n", xlab = "Training episodes (log scale)", ylab = "Value gap at wealth 26")
  axis(1, at = checkpoints, labels = c("100", "300", "1,000", "3,000", "7,500", "15,000"))
  for (i in seq_along(eps)) {
    lines(checkpoints, fits[[i]]$records$gap, type = "o", lwd = 1.8,
          pch = c(16, 17, 15)[i], lty = i, col = cols[i])
  }
  legend("topleft", inset = 0.01, horiz = TRUE, bty = "n",
         legend = c("Exploring starts", "epsilon = 0.10", "epsilon = 0.30"),
         col = cols, pch = c(16, 17, 15), lty = 1:3, lwd = 1.8)
  invisible(dev.off())

  tested <- c(1L, 3L)
  tests <- lapply(seq_along(tested), function(j) {
    i <- tested[j]
    out <- sample_exits(market, fits[[i]]$greedy, eps[i], 2605147L + j, 3000L, actions)
    data.frame(policy = labels[i], out[c("episodes", "low", "high", "mean_weeks")])
  })
  table2 <- do.call(rbind, tests)
  write.csv(table2, file.path(output_dir(), "table2.csv"), row.names = FALSE)
  print(table2, row.names = FALSE)
}
