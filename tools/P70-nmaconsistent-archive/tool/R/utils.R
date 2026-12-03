#' Helper Functions for nmaconsistent Package
#'
#' This file contains utility functions used across the package,
#' including simulation and validation helpers.

# Null coalescing operator (also in quick_validation.R, keeping here for package use)
`%||%` <- function(x, y) {
  if (is.null(x)) y else x
}


# ============================================================================
# Standard Error Handling Framework
# ============================================================================

#' Standard Error Messages for nmaconsistent
#'
#' Provides consistent error messages across the package for invalid inputs.
#' @keywords internal
stop_inconsistent_input <- function(param, value, expected) {
  stop(sprintf("Invalid '%s': %s. Expected: %s", param, value, expected),
       call. = FALSE)
}

#' Invalid Network Object Error
#'
#' Throws an error when an object is not a valid network meta-analysis object.
#' @param obj The invalid object
#' @param expected_class The expected class (default: "netmeta")
#' @keywords internal
stop_invalid_network <- function(obj, expected_class = "netmeta") {
  stop(sprintf("Network must be a %s object, not %s", expected_class, class(obj)[1]),
       call. = FALSE)
}

#' Missing Parameter Error
#'
#' Throws an error when a required parameter is missing.
#' @param param The parameter name
#' @keywords internal
stop_missing_param <- function(param) {
  stop(sprintf("Required parameter '%s' is missing", param), call. = FALSE)
}


# ============================================================================
# Input Validation Functions
# ============================================================================

#' Validate Network Object
#'
#' Validates that an object is a valid netmeta or nma.network object.
#' @param network The object to validate
#' @return TRUE if valid, otherwise throws an error
#' @keywords internal
validate_netmeta <- function(network) {
  if (!inherits(network, "netmeta") && !inherits(network, "nma.network")) {
    # Provide helpful error message for common mistakes
    if (is.data.frame(network)) {
      stop("Object is a data.frame, not a netmeta object. ",
           "Create a netmeta object first:\n",
           "  fit <- netmeta::netmeta(TE, seTE, treat1, treat2, studlab, data = your_data)",
           call. = FALSE)
    }
    stop_invalid_network(network)
  }
  if (is.null(network$TE) || is.null(network$seTE)) {
    stop("Network object missing required TE or seTE fields", call. = FALSE)
  }
  invisible(TRUE)
}

#' Validate Threshold Parameter
#'
#' Validates that a threshold value is a single numeric between 0 and 1.
#' @param threshold The threshold value to validate
#' @param param_name Parameter name for error messages (default: "threshold")
#' @return TRUE if valid, otherwise throws an error
#' @keywords internal
validate_threshold <- function(threshold, param_name = "threshold") {
  if (!is.numeric(threshold) || length(threshold) != 1) {
    stop_inconsistent_input(param_name, paste("type:", class(threshold)),
                            "single numeric value")
  }
  if (threshold <= 0 || threshold >= 1) {
    stop_inconsistent_input(param_name, threshold, "value between 0 and 1")
  }
  invisible(TRUE)
}

#' Validate Positive Integer
#'
#' Validates that a value is a positive integer.
#' @param x The value to validate
#' @param param_name Parameter name for error messages
#' @return TRUE if valid, otherwise throws an error
#' @keywords internal
validate_positive_integer <- function(x, param_name) {
  if (!is.numeric(x) || length(x) != 1 || x < 1 || x != as.integer(x)) {
    stop_inconsistent_input(param_name, x, "positive integer")
  }
  invisible(TRUE)
}

#' Validate Loop Parameter
#'
#' Validates that a loop parameter is NULL or a character vector with >=3 elements.
#' @param loop The loop parameter to validate
#' @return TRUE if valid, otherwise throws an error
#' @keywords internal
validate_loop <- function(loop) {
  if (!is.null(loop)) {
    if (!is.character(loop) || length(loop) < 3) {
      stop_inconsistent_input("loop", paste(class(loop), "with length", length(loop)),
                              "NULL or character vector with >=3 elements")
    }
  }
  invisible(TRUE)
}


#' Simulate NMA Data for Validation Studies
#'
#' Generates simulated network meta-analysis data with specified characteristics
#' for testing inconsistency detection methods.
#'
#' @param n_studies Number of studies to simulate
#' @param n_treatments Number of treatments
#' @param topology Network topology ("dense", "sparse", "star", "loop")
#' @param pattern Inconsistency pattern ("none", "single_loop", "multiple_loops")
#' @param magnitude Inconsistency magnitude (0 = consistent, >0 = inconsistent)
#' @param baseline_risk Baseline event rate
#' @param heterogeneity Between-study heterogeneity (tau^2)
#'
#' @return A data frame with columns: studlab, treat1, treat2, TE, seTE
#' @export
#' @keywords internal
simulate_nma_data <- function(n_studies = 20,
                               n_treatments = 4,
                               topology = "dense",
                               pattern = "none",
                               magnitude = 0,
                               baseline_risk = 0.2,
                               heterogeneity = 0.1) {

  # Treatment names
  treatments <- paste0("T", 1:n_treatments)

  # Generate study sizes
  study_sizes <- sample(50:200, n_studies, replace = TRUE)

  # Determine comparisons based on topology
  comparisons_per_study <- switch(topology,
    "dense" = sample(1:min(3, n_treatments - 1), n_studies, replace = TRUE),
    "sparse" = sample(1:2, n_studies, replace = TRUE, prob = c(0.7, 0.3)),
    "star" = rep(1, n_studies),  # All vs reference
    "loop" = sample(1:2, n_studies, replace = TRUE),
    sample(1:2, n_studies, replace = TRUE)
  )

  # Create multi-arm studies
  data_list <- list()
  study_counter <- 0

  for (i in seq_len(n_studies)) {
    study_counter <- study_counter + 1
    study_name <- paste0("Study_", study_counter)

    # Determine which treatments in this study
    if (topology == "star") {
      # Star: all compare to reference (T1)
      arms <- sample(2:n_treatments, 1)
      study_treatments <- c("T1", treatments[sample(2:n_treatments, arms)])
    } else {
      # Random assignment with overlap
      n_arms <- min(comparisons_per_study[i] + 1, n_treatments)
      study_treatments <- sample(treatments, n_arms)
    }

    # Generate all pairwise comparisons within the study
    n_arms <- length(study_treatments)
    if (n_arms < 2) next

    for (j in 1:(n_arms - 1)) {
      for (k in (j + 1):n_arms) {
        t1 <- study_treatments[j]
        t2 <- study_treatments[k]

        # True effect size (log odds ratio)
        # Base effect + heterogeneity + potential inconsistency
        base_effect <- rnorm(1, 0, sqrt(heterogeneity))

        # Add inconsistency if specified and this is the target loop
        if (pattern != "none" && magnitude > 0) {
          # Check if this comparison is part of inconsistency pattern
          # Simplified: add inconsistency to specific comparisons
          if (pattern == "single_loop" && n_treatments >= 3) {
            # Create inconsistency in T1-T2-T3 loop
            loop_comparisons <- list(
              c("T1", "T2"), c("T2", "T3"), c("T3", "T1")
            )
            for (loop_comp in loop_comparisons) {
              if (all(sort(c(t1, t2)) == sort(loop_comp))) {
                # Add half the magnitude to each comparison
                base_effect <- base_effect + magnitude / 3 * sample(c(-1, 1), 1)
              }
            }
          }
        }

        # Calculate standard error based on study size
        n <- study_sizes[i] / n_arms  # Divide sample size among arms
        se <- sqrt(4 / (n * baseline_risk * (1 - baseline_risk)))

        data_list[[length(data_list) + 1]] <- data.frame(
          studlab = study_name,
          treat1 = t1,
          treat2 = t2,
          TE = base_effect,
          seTE = se,
          stringsAsFactors = FALSE
        )
      }
    }
  }

  # Combine all comparisons
  if (length(data_list) == 0) {
    warning("No data generated")
    return(NULL)
  }

  sim_data <- do.call(rbind, data_list)
  rownames(sim_data) <- NULL

  return(sim_data)
}


#' Apply Inconsistency Detection Method to Data
#'
#' Applies a specified inconsistency detection method to NMA data.
#' Wraps the various inconsistency detection functions with a common interface.
#'
#' @param data NMA data frame with columns: studlab, treat1, treat2, TE, seTE
#' @param method Method to apply: "kl_divergence", "local_global_hybrid",
#'   "bootstrap", "contrast_based", "bayesian_ppp", or "gnn"
#' @param ... Additional arguments passed to the method
#'
#' @return A list with:
#'   \item{detected}{Logical, whether inconsistency was detected}
#'   \item{p_value}{Numeric, p-value (NA if not available)}
#'   \item{localized}{Logical, whether inconsistency was localized}
#'   \item{runtime}{Numeric, computation time in seconds}
#' @export
#' @keywords internal
apply_inconsistency_method <- function(data, method = "kl_divergence", ...) {

  # Load required packages
  if (!requireNamespace("netmeta", quietly = TRUE)) {
    stop("Package 'netmeta' is required but not installed.")
  }

  # Start timer
  start_time <- Sys.time()

  # Fit netmeta model
  tryCatch({
    # Ensure proper column names
    colnames(data) <- c("studlab", "treat1", "treat2", "TE", "seTE")[1:ncol(data)]

    fit <- netmeta::netmeta(
      TE = data$TE,
      seTE = data$seTE,
      treat1 = data$treat1,
      treat2 = data$treat2,
      studlab = data$studlab,
      sm = "OR",
      comb.fixed = FALSE,
      comb.random = TRUE,
      reference = "rest"
    )
  }, error = function(e) {
    return(list(
      detected = NA,
      p_value = NA,
      localized = FALSE,
      runtime = as.numeric(difftime(Sys.time(), start_time, units = "secs")),
      error = e$message
    ))
  })

  # Apply the specified method
  result <- switch(method,
    "kl_divergence" = {
      tryCatch({
        kl_res <- kl_inconsistency(fit, ...)
        list(
          detected = length(kl_res$flagged_loops) > 0,
          p_value = if (length(kl_res$p_values) > 0) min(kl_res$p_values) else NA,
          localized = length(kl_res$flagged_loops) > 0,
          method_result = kl_res
        )
      }, error = function(e) {
        list(detected = NA, p_value = NA, localized = FALSE, error = e$message)
      })
    },

    "local_global_hybrid" = {
      tryCatch({
        hyb_res <- local_global_hybrid(fit, ...)
        list(
          detected = length(hyb_res$significant_comparisons) > 0,
          p_value = hyb_res$stage1$p_value,
          localized = length(hyb_res$significant_comparisons) > 0,
          method_result = hyb_res
        )
      }, error = function(e) {
        list(detected = NA, p_value = NA, localized = FALSE, error = e$message)
      })
    },

    "bootstrap" = {
      tryCatch({
        # Use fewer bootstrap replications for quick validation
        boot_res <- bootstrap_inconsistency(fit, B = 100, ...)
        list(
          detected = boot_res$significant,
          p_value = boot_res$p_value,
          localized = FALSE,  # Bootstrap gives global result
          method_result = boot_res
        )
      }, error = function(e) {
        list(detected = NA, p_value = NA, localized = FALSE, error = e$message)
      })
    },

    "contrast_based" = {
      tryCatch({
        con_res <- contrast_inconsistency(fit, ...)
        list(
          detected = any(con_res$inconsistency_estimates$significant, na.rm = TRUE),
          p_value = if (nrow(con_res$inconsistency_estimates) > 0)
                     min(con_res$inconsistency_estimates$p_value, na.rm = TRUE) else NA,
          localized = TRUE,  # Contrast-specific
          method_result = con_res
        )
      }, error = function(e) {
        list(detected = NA, p_value = NA, localized = FALSE, error = e$message)
      })
    },

    "bayesian_ppp" = {
      # Bayesian PPP requires fitted Bayesian model - skip for quick validation
      list(
        detected = NA,
        p_value = NA,
        localized = FALSE,
        note = "Bayesian PPP requires pre-fitted Bayesian model"
      )
    },

    "gnn" = {
      tryCatch({
        gnn_res <- gnn_inconsistency(fit, ...)
        list(
          detected = any(gnn_res$probabilities > 0.7, na.rm = TRUE),
          p_value = NA,  # GNN gives probabilities, not p-values
          localized = TRUE,
          method_result = gnn_res
        )
      }, error = function(e) {
        list(detected = NA, p_value = NA, localized = FALSE, error = e$message)
      })
    },

    list(
      detected = NA,
      p_value = NA,
      localized = FALSE,
      error = paste("Unknown method:", method)
    )
  )

  # Calculate runtime
  runtime <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))
  result$runtime <- runtime

  return(result)
}


#' Count Network Loops
#'
#' Counts the number of closed loops in a network meta-analysis.
#'
#' @param network A netmeta object
#' @return Integer number of closed loops
#' @export
count_network_loops <- function(network) {
  if (is.null(network$designs)) {
    return(0)
  }

  # Simple count based on treatments
  n_treatments <- length(network$treats)
  n_studies <- length(unique(network$studlab))

  # Estimate minimum loops (this is a simplified calculation)
  # A proper implementation would use graph theory
  if (n_treatments < 3) return(0)

  # Each 3+ treatments can form loops
  # This is a rough estimate
  n_comparisons <- nrow(network$studlab.x)
  min_comparisons_for_loop <- n_treatments

  if (n_comparisons < min_comparisons_for_loop) {
    return(0)
  }

  return(max(0, n_comparisons - n_treatments + 1))
}


#' Network Density Calculation
#'
#' Calculates the density of a network (proportion of possible comparisons that exist).
#'
#' @param network A netmeta object
#' @return Numeric density value between 0 and 1
#' @export
network_density <- function(network) {
  n_treatments <- length(network$treats)
  n_comparisons <- nrow(network$studies)  # Number of unique comparisons

  # Maximum possible comparisons
  max_possible <- n_treatments * (n_treatments - 1) / 2

  if (max_possible == 0) return(0)

  return(min(1, n_comparisons / max_possible))
}


#' Create Mock Network for Testing
#'
#' Creates a mock netmeta object for testing purposes.
#'
#' @param n_studies Number of studies
#' @param n_treatments Number of treatments
#' @param tau2 Between-study heterogeneity
#' @return A netmeta-like object
#' @export
create_mock_netmeta <- function(n_studies = 15, n_treatments = 4, tau2 = 0.05) {

  # Generate mock data
  mock_data <- simulate_nma_data(
    n_studies = n_studies,
    n_treatments = n_treatments,
    topology = "dense",
    pattern = "none",
    magnitude = 0,
    heterogeneity = tau2
  )

  if (is.null(mock_data)) {
    stop("Failed to generate mock data")
  }

  # Fit netmeta
  fit <- netmeta::netmeta(
    TE = mock_data$TE,
    seTE = mock_data$seTE,
    treat1 = mock_data$treat1,
    treat2 = mock_data$treat2,
    studlab = mock_data$studlab,
    sm = "OR",
    comb.fixed = FALSE,
    comb.random = TRUE
  )

  return(fit)
}


#' Check if Network Has Loops
#'
#' Tests whether a network contains closed loops (necessary for most inconsistency methods).
#'
#' @param network A netmeta object
#' @return Logical, TRUE if network has loops
#' @export
has_loops <- function(network) {
  return(count_network_loops(network) > 0)
}


#' Get Network Summary
#'
#' Returns a summary of network characteristics.
#'
#' @param network A netmeta object
#' @return A list with network summary statistics
#' @export
get_network_summary <- function(network) {
  list(
    n_studies = length(unique(network$studlab)),
    n_treatments = length(network$treats),
    n_comparisons = nrow(network$studies),
    n_loops = count_network_loops(network),
    density = network_density(network),
    tau2 = network$tau.square,
    multi_arm_studies = sum(table(network$studlab) > 1)
  )
}


#' Format P-Value
#'
#' Formats a p-value for reporting with appropriate precision.
#'
#' @param p Numeric p-value
#' @param digits Number of decimal places
#' @return Character string with formatted p-value
#' @export
format_p_value <- function(p, digits = 4) {
  if (is.na(p)) return("N/A")
  if (p < 0.0001) return("< 0.0001")
  if (p < 0.001) return(sprintf("< %.4f", digits))
  return(sprintf("%.4f", round(p, digits)))
}


#' Create Inconsistency Summary Table
#'
#' Creates a summary table comparing results across multiple methods.
#'
#' @param results List of results from inconsistency detection methods
#' @param network_name Optional name for the network
#' @return A data frame with method comparison
#' @export
create_inconsistency_summary <- function(results, network_name = "Network") {
  summary_rows <- list()

  for (method_name in names(results)) {
    res <- results[[method_name]]

    # Skip if error
    if (!is.null(res$error)) {
      summary_rows[[method_name]] <- data.frame(
        Network = network_name,
        Method = method_name,
        Detected = NA,
        P_Value = NA,
        Localized = NA,
        Status = "Error",
        stringsAsFactors = FALSE
      )
      next
    }

    # Extract detection status
    detected <- if (!is.null(res$detected)) {
      ifelse(res$detected, "Yes", "No")
    } else {
      "Unknown"
    }

    # Extract p-value
    p_val <- if (!is.null(res$p_value)) {
      format_p_value(res$p_value)
    } else {
      "N/A"
    }

    # Extract localization
    localized <- if (!is.null(res$localized)) {
      ifelse(res$localized, "Yes", "No")
    } else {
      "N/A"
    }

    summary_rows[[method_name]] <- data.frame(
      Network = network_name,
      Method = method_name,
      Detected = detected,
      P_Value = p_val,
      Localized = localized,
      Status = "OK",
      stringsAsFactors = FALSE
    )
  }

  do.call(rbind, summary_rows)
}
