#' Null Coalescing Operator
#'
#' Provides %||% operator for null coalescing (returns first non-null value)
#' @keywords internal
`%||%` <- function(x, y) {
  if (is.null(x)) y else x
}


#' Quick Validation Script for Inconsistency Detection Methods
#'
#' A lightweight version of the full simulation validation that runs quickly
#' for testing purposes. Use this to verify the methods work before running
#' the full validation study.
#'
#' @description
#' This script runs a smaller validation study with:
#' - 3 topologies (dense, sparse, star)
#' - 2 patterns (none, single_loop)
#' - 2 magnitudes (0, 0.5)
#' - 10 replications per scenario
#' - 4 methods (kl_divergence, hybrid, bootstrap, contrast)
#'
#' Total: 3 \\u00d7 2 \\u00d7 2 \\u00d7 10 \\u00d7 4 = 480 simulations (runs in ~5-10 minutes)
#'
#' @export
#' @examples
#' \dontrun{
#' # Run quick validation
#' source("R/quick_validation.R")
#' results <- run_quick_validation()
#' print(results)
#' }
run_quick_validation <- function() {

  cat("======================================\n")
  cat("Quick Validation Study\n")
  cat("======================================\n\n")

  # Set seed for reproducibility
  set.seed(12345)

  # Define simplified scenarios
  topologies <- c("dense", "sparse", "star")
  patterns <- c("none", "single_loop")
  magnitudes <- c(0, 0.5)

  n_replications <- 10
  methods_to_test <- c("kl_divergence", "local_global_hybrid",
                       "bootstrap", "contrast_based")

  cat(sprintf("Config: %d topologies \\u00d7 %d patterns \\u00d7 %d magnitudes\n",
              length(topologies), length(patterns), length(magnitudes)))
  cat(sprintf("Replications: %d\n", n_replications))
  cat(sprintf("Methods: %s\n\n", paste(methods_to_test, collapse = ", ")))

  # Initialize results storage
  all_results <- list()

  # Run scenarios
  scenario_id <- 0
  for (topo in topologies) {
    for (pat in patterns) {
      for (mag in magnitudes) {
        scenario_id <- scenario_id + 1

        cat(sprintf("\rScenario %d/12: %s | %s | mag=%.1f",
                    scenario_id, topo, pat, mag))

        # Generate scenario parameters
        n_studies <- sample(15:25, 1)
        n_treatments <- sample(3:5, 1)
        baseline_risk <- runif(1, 0.15, 0.25)
        heterogeneity <- runif(1, 0.05, 0.15)

        # Run replications
        for (rep in seq_len(n_replications)) {

          # Simulate data
          sim_data <- simulate_nma_data(
            n_studies = n_studies,
            n_treatments = n_treatments,
            topology = topo,
            pattern = pat,
            magnitude = mag,
            baseline_risk = baseline_risk,
            heterogeneity = heterogeneity
          )

          # Skip if data generation failed
          if (is.null(sim_data) || nrow(sim_data) < 3) {
            next
          }

          # Test each method
          for (method in methods_to_test) {
            result <- tryCatch({
              apply_inconsistency_method(sim_data, method)
            }, error = function(e) {
              list(
                detected = NA,
                p_value = NA,
                localized = FALSE,
                runtime = NA
              )
            })

            # Store result
            all_results[[length(all_results) + 1]] <- data.frame(
              scenario_id = scenario_id,
              replication = rep,
              method = method,
              topology = topo,
              pattern = pat,
              magnitude = mag,
              detected = ifelse(mag > 0, result$detected, result$detected),
              p_value = result$p_value,
              runtime = result$runtime,
              true_inconsistency = mag > 0,
              stringsAsFactors = FALSE
            )
          }
        }
      }
    }
  }

  cat("\n\n")

  # Aggregate results
  combined <- do.call(rbind, all_results)

  # Calculate performance metrics by method
  performance <- combined %>%
    dplyr::group_by(method) %>%
    dplyr::summarise(
      n_sims = dplyr::n(),

      # Power: proportion detected when true inconsistency (mag > 0)
      power = mean(detected[true_inconsistency], na.rm = TRUE),

      # Type I error: proportion detected when NO inconsistency (mag = 0)
      type_I_error = mean(detected[!true_inconsistency], na.rm = TRUE),

      # Overall detection rate
      detection_rate = mean(detected, na.rm = TRUE),

      # Mean runtime
      mean_runtime = mean(runtime, na.rm = TRUE),

      .groups = "drop"
    )

  # Format output
  cat("Performance Summary:\n")
  cat("===================\n\n")

  print(performance[, c("method", "power", "type_I_error", "mean_runtime")])

  cat("\n")
  cat("Interpretation:\n")
  cat("- Power: Proportion of true inconsistencies detected (target: >0.80)\n")
  cat("- Type I error: False positive rate (target: 0.05)\n")
  cat("- Runtime: Mean computation time in seconds\n")

  cat("\nResults saved to: outputs/quick_validation_results.csv\n")

  # Save results
  if (!dir.exists("outputs")) {
    dir.create("outputs")
  }

  write.csv(performance, "outputs/quick_validation_results.csv", row.names = FALSE)
  write.csv(combined, "outputs/quick_validation_detailed.csv", row.names = FALSE)

  # Return results invisibly
  invisible(list(
    performance = performance,
    detailed = combined,
    config = list(
      topologies = topologies,
      patterns = patterns,
      magnitudes = magnitudes,
      n_replications = n_replications,
      methods = methods_to_test
    )
  ))
}


#' Mini Validation - Single Scenario Test
#'
#' Even simpler test that runs just one scenario with all methods.
#' Useful for quickly checking that methods work correctly.
#'
#' @export
run_mini_validation <- function() {

  cat("Mini Validation Test\n")
  cat("====================\n\n")

  set.seed(123)

  # Create a simple test scenario
  cat("Generating test data...\n")

  # Known inconsistency: T1-T2-T3 loop
  # T1-T2: 0.3, T2-T3: 0.2, T3-T1: 0.6 (inconsistent!)
  sim_data <- data.frame(
    studlab = c(rep("Study1", 3), rep("Study2", 2), rep("Study3", 3),
                rep("Study4", 2), rep("Study5", 3)),
    treat1 = c("T1", "T2", "T3", "T1", "T3", "T2", "T3", "T4",
               "T1", "T4", "T2", "T4", "T3"),
    treat2 = c("T2", "T3", "T1", "T3", "T1", "T3", "T4", "T2",
               "T4", "T1", "T4", "T2", "T4"),
    TE = c(rnorm(3, 0.3, 0.05),   # T1-T2
           rnorm(2, 0.2, 0.05),   # T2-T3
           rnorm(3, 0.6, 0.05),   # T3-T1 (INCONSISTENT!)
           rnorm(2, 0.15, 0.05),  # T1-T4
           rnorm(3, -0.1, 0.05)), # T2-T4, T3-T4
    seTE = runif(13, 0.08, 0.12),
    stringsAsFactors = FALSE
  )

  # Remove self-comparisons (if any)
  sim_data <- sim_data[sim_data$treat1 != sim_data$treat2, ]

  cat("Testing methods...\n\n")

  # Test each method
  methods <- c("kl_divergence", "local_global_hybrid",
               "bootstrap", "contrast_based")

  results <- list()

  for (method in methods) {
    cat(sprintf("Testing %s...", method))

    start_time <- Sys.time()

    result <- tryCatch({
      apply_inconsistency_method(sim_data, method)
    }, error = function(e) {
      list(detected = NA, p_value = NA, error = e$message)
    })

    runtime <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))

    cat(sprintf(" Detected: %s, p-value: %.4f, Runtime: %.2fs\n",
                ifelse(is.na(result$detected), "ERROR",
                       ifelse(result$detected, "YES", "NO")),
                result$p_value %||% NA,
                runtime))

    results[[method]] <- c(result, runtime = runtime)
  }

  cat("\nMini validation complete!\n")

  invisible(results)
}
