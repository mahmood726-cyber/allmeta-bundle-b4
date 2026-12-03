#' Method Comparison and Recommendation Functions
#'
#' Tools for comparing inconsistency detection methods and getting recommendations

#' Compare All Inconsistency Methods
#'
#' Applies all available inconsistency detection methods to a network
#' and returns a comprehensive comparison.
#'
#' @param network A netmeta object
#' @param methods Methods to run (default: all except GNN)
#' @param bootstrap_replications Number of bootstrap replications (default: 500 for speed)
#' @param parallel Use parallel processing (default: FALSE)
#' @param n_cores Number of cores for parallel processing (default: 4)
#'
#' @return A list containing:
#'   \item{results}{List of results from each method}
#'   \item{summary}{Data frame with method comparison}
#'   \item{recommendation}{Recommended action based on consensus}
#' @export
#' @examples
#' \dontrun{
#' comparison <- compare_all_methods(network)
#' print(comparison$summary)
#' print(comparison$recommendation)
#' }
compare_all_methods <- function(network,
                                 methods = c("kl_divergence", "local_global_hybrid",
                                            "bootstrap", "contrast_based"),
                                 bootstrap_replications = 500,
                                 parallel = FALSE,
                                 n_cores = 4) {

  cat("Running all inconsistency detection methods...\n")
  cat("================================================\n\n")

  results <- list()
  summary_list <- list()

  # Run each method
  for (i in seq_along(methods)) {
    method <- methods[i]
    cat(sprintf("[%d/%d] Running %s...", i, length(methods),
                pretty_method_name(method)))

    start_time <- Sys.time()

    result <- tryCatch({
      switch(method,
        "kl_divergence" = kl_inconsistency(network),
        "local_global_hybrid" = local_global_hybrid(network),
        "bootstrap" = bootstrap_inconsistency(network, B = bootstrap_replications),
        "contrast_based" = contrast_inconsistency(network),
        "bayesian_ppp" = {
          warning("Bayesian PPP requires fitted Bayesian model, skipping")
          list(error = "Requires Bayesian model")
        },
        "gnn" = {
          warning("GNN is exploratory only, excluding from primary analysis")
          list(error = "Exploratory only" )
        },
        list(error = paste("Unknown method:", method))
      )
    }, error = function(e) {
      list(error = e$message)
    })

    runtime <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))

    if (!is.null(result$error)) {
      cat(sprintf(" ERROR: %s\n", result$error))
    } else {
      cat(sprintf(" Complete (%.2fs)\n", runtime))
    }

    results[[method]] <- result

    # Extract summary info
    summary_list[[method]] <- extract_method_summary(result, method, runtime)
  }

  cat("\n")

  # Create summary data frame
  summary_df <- do.call(rbind, summary_list)
  rownames(summary_df) <- NULL

  # Generate recommendation
  recommendation <- generate_recommendation(summary_df)

  return(list(
    results = results,
    summary = summary_df,
    recommendation = recommendation
  ))
}


#' Extract Method Summary
#'
#' Extracts key information from a method result for comparison.
#'
#' @param result Method result
#' @param method Method name
#' @param runtime Runtime in seconds
#' @return Data frame row with summary
#' @keywords internal
extract_method_summary <- function(result, method, runtime) {

  # Handle error case
  if (!is.null(result$error)) {
    return(data.frame(
      method = pretty_method_name(method),
      detected = NA,
      p_value = NA,
      significant = NA,
      localized = NA,
      runtime = runtime,
      status = "Error",
      stringsAsFactors = FALSE
    ))
  }

  # Extract detection status
  detected <- if (!is.null(result$detected)) {
    result$detected
  } else if (!is.null(result$flagged_loops)) {
    length(result$flagged_loops) > 0
  } else if (!is.null(result$significant_comparisons)) {
    length(result$significant_comparisons) > 0
  } else if (!is.null(result$inconsistency_estimates)) {
    any(result$inconsistency_estimates$significant, na.rm = TRUE)
  } else {
    NA
  }

  # Extract p-value
  p_value <- if (!is.null(result$p_value)) {
    result$p_value
  } else if (!is.null(result$stage1)) {
    result$stage1$p_value
  } else {
    NA
  }

  # Extract localization info
  localized <- if (!is.null(result$localized)) {
    result$localized
  } else if (!is.null(result$significant_comparisons)) {
    length(result$significant_comparisons) > 0
  } else if (!is.null(result$flagged_loops)) {
    length(result$flagged_loops) > 0
  } else {
    NA
  }

  data.frame(
    method = pretty_method_name(method),
    detected = detected,
    p_value = p_value,
    significant = if (!is.na(p_value)) p_value < 0.05 else NA,
    localized = localized,
    runtime = runtime,
    status = "OK",
    stringsAsFactors = FALSE
  )
}


#' Generate Recommendation
#'
#' Generates a recommendation based on method consensus.
#'
#' @param summary_df Summary data frame from compare_all_methods
#' @return List with recommendation details
#' @keywords internal
generate_recommendation <- function(summary_df) {

  # Filter out errors and NAs
  valid_results <- summary_df[summary_df$status == "OK" &
                                !is.na(summary_df$detected), ]

  if (nrow(valid_results) == 0) {
    return(list(
      consensus = "Unknown",
      confidence = "Low",
      message = "All methods failed or returned NA results",
      action = "Review network structure and data quality"
    ))
  }

  # Count detections
  n_detected <- sum(valid_results$detected, na.rm = TRUE)
  n_total <- nrow(valid_results)
  prop_detected <- n_detected / n_total

  # Determine consensus
  if (n_detected == 0) {
    consensus <- "No inconsistency detected"
    action <- "Network appears consistent; no action needed"
    confidence <- "High"
  } else if (n_detected == n_total) {
    consensus <- "Strong evidence of inconsistency"
    action <- "Investigate sources: clinical heterogeneity, methodological differences, or publication bias"
    confidence <- "High"
  } else if (prop_detected >= 0.6) {
    consensus <- "Moderate evidence of inconsistency"
    action <- "Multiple methods suggest inconsistency; investigate potential sources"
    confidence <- "Moderate"
  } else if (prop_detected >= 0.4) {
    consensus <- "Limited evidence of inconsistency"
    action <- "Some methods suggest inconsistency; compare p-values and investigate discrepancies"
    confidence <- "Low"
  } else {
    consensus <- "Minimal evidence of inconsistency"
    action <- "Few methods detected inconsistency; network likely consistent with minor uncertainties"
    confidence <- "Moderate"
  }

  # Get p-value range
  p_values <- valid_results$p_value[!is.na(valid_results$p_value)]
  p_range <- if (length(p_values) > 0) {
    sprintf("%.4f - %.4f", min(p_values), max(p_values))
  } else {
    "N/A"
  }

  return(list(
    consensus = consensus,
    confidence = confidence,
    n_detected = n_detected,
    n_total = n_total,
    proportion = prop_detected,
    p_value_range = p_range,
    message = sprintf("%s (%.0f%% of methods, %s confidence)",
                     consensus, prop_detected * 100, confidence),
    action = action
  ))
}


#' Recommend Method for Network
#'
#' Recommends the most appropriate inconsistency detection method(s)
#' based on network characteristics.
#'
#' @param network A netmeta object
#' @param purpose Analysis purpose ("exploratory", "confirmatory", "validation")
#' @param time_constraint Time available ("quick", "standard", "unlimited")
#'
#' @return List with method recommendations and rationale
#' @export
#' @examples
#' \dontrun{
#' recommendation <- recommend_method(network, purpose = "confirmatory")
#' print(recommendation$primary)
#' print(recommendation$rationale)
#' }
recommend_method <- function(network, purpose = "confirmatory",
                              time_constraint = "standard") {

  # Get network characteristics
  net_info <- get_network_summary(network)

  recommendations <- list()

  # Determine based on network characteristics
  if (net_info$n_loops == 0) {
    recommendations$primary <- "None (star network)"
    recommendations$rationale <- "Network has no closed loops; inconsistency cannot be assessed"
    recommendations$alternatives <- character(0)
    return(recommendations)
  }

  # Sparse network recommendation
  if (net_info$density < 0.5) {
    recommendations$primary <- "Bootstrap"
    recommendations$rationale <- "Sparse network: Bootstrap performs well with limited connectivity"
    recommendations$alternatives <- c("Local-Global Hybrid", "KL Divergence")
  }
  # Dense network recommendation
  else if (net_info$density > 0.7) {
    recommendations$primary <- "KL Divergence"
    recommendations$rationale <- "Dense network: KL divergence has good power with many connections"
    recommendations$alternatives <- c("Contrast-Based", "Local-Global Hybrid")
  }
  # Standard network
  else {
    switch(purpose,
      "exploratory" = {
        recommendations$primary <- "Local-Global Hybrid"
        recommendations$rationale <- "Exploratory analysis: Hybrid provides both global and local information"
        recommendations$alternatives <- c("KL Divergence", "Bootstrap")
      },
      "confirmatory" = {
        recommendations$primary <- "KL Divergence"
        recommendations$rationale <- "Confirmatory analysis: KL divergence has good statistical properties"
        recommendations$alternatives <- c("Bootstrap", "Local-Global Hybrid")
      },
      "validation" = {
        recommendations$primary <- "Bootstrap"
        recommendations$rationale <- "Validation: Non-parametric approach with minimal assumptions"
        recommendations$alternatives <- c("KL Divergence", "Local-Global Hybrid")
      },
      {
        recommendations$primary <- "KL Divergence"
        recommendations$rationale <- "Standard choice: KL divergence has good overall performance"
        recommendations$alternatives <- c("Local-Global Hybrid", "Bootstrap")
      }
    )
  }

  # Adjust for time constraint
  if (time_constraint == "quick") {
    if (!recommendations$primary %in% c("KL Divergence", "Local-Global Hybrid")) {
      recommendations$alternatives <- c(recommendations$primary, recommendations$alternatives)
      recommendations$primary <- "KL Divergence"
      recommendations$rationale <- paste(recommendations$rationale,
                                        "(adjusted for quick analysis)")
    }
  }

  # Add method details
  recommendations$method_details <- get_method_details(recommendations$primary)

  return(recommendations)
}


#' Get Method Details
#'
#' Returns details about a specific method.
#'
#' @param method Method name (pretty format)
#' @return List with method details
#' @keywords internal
get_method_details <- function(method) {

  details <- list(
    "KL Divergence" = list(
      description = "Information-theoretic comparison of direct and indirect evidence",
      strengths = c("Good statistical power", "Loop-specific localization",
                   "Accounts for correlation", "Fast computation"),
      limitations = c("Requires loop structure", "Permutation-based p-value"),
      assumptions = c("Network has closed loops", "Approximate normality"),
      runtime = "Fast (< 2s)",
      multi_arm = "Yes (correlation adjustment)"
    ),
    "Local-Global Hybrid" = list(
      description = "Hierarchical testing combining global and local approaches",
      strengths = c("Controls family-wise error", "Provides localization",
                   "Good power", "Clear interpretation"),
      limitations = c("Two-stage procedure", "May miss weak inconsistencies"),
      assumptions = c("Network has loops", "Correct SE pooling"),
      runtime = "Fast (< 2s)",
      multi_arm = "Yes (SE adjustment)"
    ),
    "Bootstrap" = list(
      description = "Non-parametric bootstrap resampling",
      strengths = c("Distribution-free", "Preserves multi-arm structure",
                   "Provides confidence intervals", "Robust"),
      limitations = c("Computationally intensive", "Requires sufficient studies"),
      assumptions = c("Representative sample", "Exchangeability"),
      runtime = "Moderate (5-30s depending on B)",
      multi_arm = "Yes (resamples by study)"
    ),
    "Contrast-Based" = list(
      description = "Models inconsistency at contrast level",
      strengths = c("Parsimonious", "Explicit covariance matrix",
                   "Contrast-specific estimates", "Fast"),
      limitations = c("Model-based assumptions", "Requires convergence"),
      assumptions = c("Correct covariance structure", "Normality"),
      runtime = "Fast (< 2s)",
      multi_arm = "Yes (full covariance)"
    ),
    "Bayesian PPP" = list(
      description = "Posterior predictive p-values for Bayesian models",
      strengths = c("Natural uncertainty quantification",
                   "Works with Bayesian NMA", "Intuitive interpretation"),
      limitations = c("Requires fitted Bayesian model", "Computationally intensive"),
      assumptions = c("Bayesian model correct", "MCMC convergence"),
      runtime = "Slow (requires model fitting)",
      multi_arm = "Yes (posterior adjustment)"
    ),
    "GNN/Heuristic" = list(
      description = "Graph-based heuristic scoring (exploratory only)",
      strengths = c("Fast", "No assumptions", "Identifies patterns"),
      limitations = c("NOT validated", "Heuristic probabilities only",
                   "Not for publication"),
      assumptions = c("None (heuristic)"),
      runtime = "Very fast (< 1s)",
      multi_arm = "N/A"
    )
  )

  details[[method]]
}


#' Print Method Comparison Summary
#'
#' Prints a formatted summary of method comparison results.
#'
#' @param comparison_result Output from compare_all_methods()
#' @param include_details Include detailed results (default: TRUE)
#'
#' @return Invisible NULL (prints to console)
#' @export
#' @examples
#' \dontrun{
#' comparison <- compare_all_methods(network)
#' print_comparison_summary(comparison)
#' }
print_comparison_summary <- function(comparison_result, include_details = TRUE) {

  cat("\n")
  cat("========================================\n")
  cat("Inconsistency Detection Summary\n")
  cat("========================================\n\n")

  # Print recommendation
  rec <- comparison_result$recommendation
  cat("RECOMMENDATION:\n")
  cat("---------------\n")
  cat(sprintf("Consensus: %s\n", rec$message))
  cat(sprintf("Action: %s\n\n", rec$action))

  # Print summary table
  cat("METHOD RESULTS:\n")
  cat("---------------\n")
  print(comparison_result$summary[, c("method", "detected", "significant",
                                       "localized", "runtime", "status")])

  cat("\n")

  # Print detailed results if requested
  if (include_details) {
    cat("DETAILED RESULTS:\n")
    cat("-----------------\n")

    for (method in names(comparison_result$results)) {
      result <- comparison_result$results[[method]]

      if (!is.null(result$error)) {
        cat(sprintf("\n%s: ERROR - %s\n", pretty_method_name(method), result$error))
      } else {
        cat(sprintf("\n%s:\n", pretty_method_name(method)))

        # Print method-specific details
        if (!is.null(result$flagged_loops) && length(result$flagged_loops) > 0) {
          cat(sprintf("  Flagged loops: %s\n",
                     paste(result$flagged_loops, collapse = ", ")))
        }

        if (!is.null(result$significant_comparisons) &&
            length(result$significant_comparisons) > 0) {
          cat(sprintf("  Significant comparisons: %s\n",
                     paste(result$significant_comparisons, collapse = ", ")))
        }

        if (!is.null(result$p_value)) {
          cat(sprintf("  P-value: %.4f\n", result$p_value))
        }

        if (!is.null(result$stability_index)) {
          cat(sprintf("  Stability index: %.2f\n", result$stability_index))
        }
      }
    }

    cat("\n")
  }

  cat("========================================\n\n")

  invisible(NULL)
}


#' Export Comparison Results
#'
#' Exports comparison results to CSV for further analysis.
#'
#' @param comparison_result Output from compare_all_methods()
#' @param output_dir Output directory (default: "outputs")
#' @param prefix File name prefix (default: "comparison")
#'
#' @return Invisible vector of file paths
#' @export
#' @examples
#' \dontrun{
#' comparison <- compare_all_methods(network)
#' export_comparison(comparison, output_dir = "my_results")
#' }
export_comparison <- function(comparison_result,
                               output_dir = "outputs",
                               prefix = "comparison") {

  # Create output directory if needed
  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }

  # Export summary
  summary_file <- file.path(output_dir, sprintf("%s_summary.csv", prefix))
  write.csv(comparison_result$summary, summary_file, row.names = FALSE)

  # Export detailed results
  detailed_list <- list()

  for (method in names(comparison_result$results)) {
    result <- comparison_result$results[[method]]

    # Extract comparable metrics
    detailed_row <- data.frame(
      method = method,
      detected = if (!is.null(result$detected)) result$detected else NA,
      p_value = if (!is.null(result$p_value)) result$p_value else NA,
      localized = if (!is.null(result$localized)) result$localized else NA,
      runtime = if (!is.null(result$runtime)) result$runtime else NA,
      n_flagged = if (!is.null(result$flagged_loops)) {
        length(result$flagged_loops)
      } else if (!is.null(result$significant_comparisons)) {
        length(result$significant_comparisons)
      } else {
        NA
      },
      stringsAsFactors = FALSE
    )

    detailed_list[[method]] <- detailed_row
  }

  detailed_df <- do.call(rbind, detailed_list)

  detailed_file <- file.path(output_dir, sprintf("%s_detailed.csv", prefix))
  write.csv(detailed_df, detailed_file, row.names = FALSE)

  # Export recommendation
  rec <- comparison_result$recommendation
  rec_df <- data.frame(
    consensus = rec$consensus,
    confidence = rec$confidence,
    n_detected = rec$n_detected,
    n_total = rec$n_total,
    proportion = rec$proportion,
    p_value_range = rec$p_value_range,
    action = rec$action,
    stringsAsFactors = FALSE
  )

  rec_file <- file.path(output_dir, sprintf("%s_recommendation.csv", prefix))
  write.csv(rec_df, rec_file, row.names = FALSE)

  cat(sprintf("\nExported comparison results to:\n"))
  cat(sprintf("  - %s\n", summary_file))
  cat(sprintf("  - %s\n", detailed_file))
  cat(sprintf("  - %s\n", rec_file))

  invisible(c(summary_file, detailed_file, rec_file))
}


#' Create Method Decision Tree
#'
#' Creates a decision tree for selecting the appropriate inconsistency
#' detection method based on network characteristics and analysis goals.
#'
#' @param network Optional netmeta object to auto-populate characteristics
#' @return A decision tree as a nested list
#' @export
#' @examples
#' \dontrun{
#' # Interactive decision tree
#' tree <- create_method_decision_tree()
#'
#' # With network characteristics
#' tree <- create_method_decision_tree(network)
#' }
create_method_decision_tree <- function(network = NULL) {

  # If network provided, get characteristics
  if (!is.null(network)) {
    net_info <- get_network_summary(network)

    cat("\nNetwork Characteristics:\n")
    cat("-----------------------\n")
    cat(sprintf("  Treatments: %d\n", net_info$n_treatments))
    cat(sprintf("  Studies: %d\n", net_info$n_studies))
    cat(sprintf("  Comparisons: %d\n", net_info$n_comparisons))
    cat(sprintf("  Loops: %d\n", net_info$n_loops))
    cat(sprintf("  Density: %.2f\n", net_info$density))
    cat(sprintf("  Multi-arm studies: %d\n", net_info$multi_arm_studies))
    cat("\n")
  }

  # Decision tree structure
  tree <- list(
    name = "Root",
    question = "What is your primary analysis goal?",

    branches = list(
      exploratory = list(
        name = "Exploratory Analysis",
        question = "What is your network structure?",

        branches = list(
          sparse = list(
            name = "Sparse Network (density < 0.5)",
            recommendation = "Bootstrap",
            rationale = "Performs well with limited connectivity",
            alternatives = c("Local-Global Hybrid", "KL Divergence")
          ),
          dense = list(
            name = "Dense Network (density >= 0.5)",
            recommendation = "Local-Global Hybrid",
            rationale = "Provides both global and local information",
            alternatives = c("KL Divergence", "Bootstrap")
          )
        )
      ),

      confirmatory = list(
        name = "Confirmatory Analysis",
        question = "What is your network structure?",

        branches = list(
          sparse = list(
            name = "Sparse Network (density < 0.5)",
            recommendation = "Bootstrap",
            rationale = "Non-parametric, minimal assumptions",
            alternatives = c("KL Divergence", "Local-Global Hybrid")
          ),
          dense = list(
            name = "Dense Network (density >= 0.5)",
            recommendation = "KL Divergence",
            rationale = "Best statistical properties for dense networks",
            alternatives = c("Local-Global Hybrid", "Bootstrap")
          )
        )
      ),

      validation = list(
        name = "Validation / Sensitivity Analysis",
        question = "What type of validation?",

        branches = list(
          cross_method = list(
            name = "Cross-Method Validation",
            recommendation = "Run Multiple Methods",
            rationale = "Compare KL Divergence, Hybrid, and Bootstrap",
            alternatives = "Use consensus approach"
          ),
          robustness = list(
            name = "Robustness Check",
            recommendation = "Bootstrap",
            rationale = "Non-parametric, tests stability",
            alternatives = "Contrast-Based (model-based check)"
          )
        )
      )
    )
  )

  # Return tree and optionally navigate it
  class(tree) <- c("decision_tree", "list")
  return(tree)
}


#' Print Decision Tree
#'
#' Prints the decision tree in a formatted way.
#'
#' @param tree Output from create_method_decision_tree()
#' @param indent Current indentation level (for recursion)
#'
#' @return Invisible NULL
#' @export
#' @keywords internal
print.decision_tree <- function(tree, indent = 0) {

  prefix <- paste(rep("  ", indent), collapse = "")

  cat(sprintf("%s%s\n", prefix, tree$name))

  if (!is.null(tree$question)) {
    cat(sprintf("%s  Question: %s\n", prefix, tree$question))
  }

  if (!is.null(tree$recommendation)) {
    cat(sprintf("%s  \\u2192 Recommendation: %s\n", prefix, tree$recommendation))
    cat(sprintf("%s  \\u2192 Rationale: %s\n", prefix, tree$rationale))
    if (!is.null(tree$alternatives)) {
      cat(sprintf("%s  \\u2192 Alternatives: %s\n", prefix,
                 paste(tree$alternatives, collapse = ", ")))
    }
  }

  if (!is.null(tree$branches)) {
    for (branch in tree$branches) {
      print.decision_tree(branch, indent + 1)
    }
  }

  invisible(NULL)
}


#' Navigate Decision Tree
#'
#' Interactive navigation of the decision tree.
#'
#' @param tree Output from create_method_decision_tree()
#'
#' @return Recommended method(s)
#' @export
#' @examples
#' \dontrun{
#' tree <- create_method_decision_tree()
#' navigate_tree(tree)
#' }
navigate_tree <- function(tree) {

  current <- tree

  while (!is.null(current$branches)) {
    # Print current node
    cat(sprintf("\n=== %s ===\n", current$name))
    if (!is.null(current$question)) {
      cat(current$question)
      cat("\n")
    }

    # Print options
    options <- names(current$branches)
    for (i in seq_along(options)) {
      cat(sprintf("  %d. %s\n", i, options[i]))
    }

    # Get user input
    choice <- readline(prompt = "Enter choice (or 'q' to quit): ")

    if (tolower(choice) == "q") {
      cat("\nExiting decision tree.\n")
      return(NULL)
    }

    choice_num <- as.integer(choice)

    if (is.na(choice_num) || choice_num < 1 || choice_num > length(options)) {
      cat("Invalid choice. Please try again.\n")
      next
    }

    # Move to selected branch
    current <- current$branches[[options[choice_num]]]
  }

  # Reached recommendation
  cat(sprintf("\n=== RECOMMENDATION ===\n"))
  cat(sprintf("Method: %s\n", current$recommendation))
  cat(sprintf("Rationale: %s\n", current$rationale))
  if (!is.null(current$alternatives)) {
    cat(sprintf("Alternatives: %s\n", paste(current$alternatives, collapse = ", ")))
  }

  return(current)
}
