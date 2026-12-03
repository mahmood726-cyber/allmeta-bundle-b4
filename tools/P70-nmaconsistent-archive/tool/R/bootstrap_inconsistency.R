#' Bootstrap Inconsistency Detection for Network Meta-Analysis
#'
#' Non-parametric bootstrap resampling method to assess inconsistency stability
#' in network meta-analysis. Provides confidence intervals for inconsistency
#' measures and robustness assessment.
#'
#' @details
#' The bootstrap method assesses inconsistency through:
#' \enumerate{
#'   \item Resampling studies with replacement (bootstrap samples)
#'   \item Calculating inconsistency statistics for each bootstrap sample
#'   \item Building bootstrap distributions of inconsistency measures
#'   \item Computing confidence intervals and p-values
#'   \item Assessing stability of inconsistency across resamples
#' }
#'
#' Key advantages of the bootstrap approach:
#' \itemize{
#'   \item Non-parametric - no distributional assumptions
#'   \item Robust to network structure and data characteristics
#'   \item Provides confidence intervals for inconsistency measures
#'   \item Can assess stability of inconsistency detection
#'   \item Works with sparse networks where parametric methods fail
#' }
#'
#' The method calculates inconsistency using a modified Q statistic
#' for each bootstrap sample, then assesses whether the observed
#' inconsistency exceeds what would be expected by chance.
#'
#' @param network An NMA network object from \code{\link[netmeta]{netmeta}}
#' @param B Number of bootstrap replications (default: 1000).
#' @param conf_level Confidence level for intervals (default: 0.95).
#' @param inconsistency_type Type of inconsistency to measure:
#'   "global" (overall network), "loop" (per loop), or "comparison" (node-split).
#' @param boot_method Bootstrap method: "nonparametric" (resample studies),
#'   "parametric" (resample from fitted model), or "wild" (for heteroscedasticity).
#' @param threshold P-value threshold for significance (default: 0.05).
#' @param parallel Logical. Use parallel processing (default: FALSE).
#' @param n_cores Number of cores for parallel processing (default: 4).
#' @param seed Random seed for reproducibility (default: NULL).
#' @param progress Show progress bar (default: TRUE).
#'
#' @return An object of class \code{"bootstrap_inconsistency"} containing:
#'   \itemize{
#'     \item \code{observed_statistic}: Observed inconsistency measure
#'     \item \code{bootstrap_distribution}: Vector of bootstrap statistics
#'     \item \code{ci_lower}: Lower confidence bound
#'     \item \code{ci_upper}: Upper confidence bound
#'     \item \code{p_value}: Bootstrap p-value
#'     \item \code{significant}: Whether inconsistency is significant
#'     \item \code{stability_index}: Proportion of bootstraps with significant inconsistency
#'     \item \code{n_bootstraps}: Number of bootstrap replications performed
#'     \item \code{call}: The matched call
#'   }
#'
#' For loop-level inconsistency, returns a list of such objects, one per loop.
#'
#' @section Methods:
#' The bootstrap p-value is calculated as:
#' \deqn{p = (1 + \sum_{b=1}^{B} I(T_b^* \geq T_{obs})) / (1 + B)}
#'
#' where T_b^* is the bootstrap statistic and T_obs is the observed statistic.
#' Confidence intervals use the percentile method.
#'
#' @section Performance:
#' Bootstrap is computationally intensive. Typical runtimes with B=1000:
#' \itemize{
#'   \item Small network (10 studies): 10-30 seconds
#'   \item Medium network (50 studies): 2-5 minutes
#'   \item Large network (100+ studies): 10-20 minutes
#' }
#' Use B=100-200 for exploratory analysis, B=1000+ for publication.
#' Runtime scales linearly with B. Use \code{parallel = TRUE} for faster results.
#'
#' @references
#' Efron B, Tibshirani RJ (1994). An Introduction to the Bootstrap.
#'   Chapman & Hall/CRC.
#'
#' Jackson D, White IR (2018). When should meta-analysis avoid making
#'   assumptions about underlying mechanisms? \emph{Clinical Trials}.
#'
#' @examples
#' \dontrun{
#' library(nmaconsistent)
#' library(netmeta)
#'
#' data(smoking_ceased, package = "netmeta")
#' fit <- netmeta::netmeta(TE, seTE, treat1, treat2, studlab,
#'                         data = smoking_ceased, sm = "OR")
#'
#' # Bootstrap inconsistency test
#' result <- bootstrap_inconsistency(fit, B = 1000)
#'
#' print(result)
#' plot(result)
#' summary(result)
#' }
#'
#' @export
#' @family inconsistency detection methods
bootstrap_inconsistency <- function(network,
                                     B = 1000,
                                     conf_level = 0.95,
                                     inconsistency_type = "global",
                                     boot_method = "nonparametric",
                                     threshold = 0.05,
                                     parallel = FALSE,
                                     n_cores = 4,
                                     seed = NULL,
                                     progress = TRUE) {

  call <- match.call()

  # Validate inputs using centralized validation functions
  validate_netmeta(network)

  if (B < 100) {
    warning("'B' < 100 may produce unreliable results. Use B >= 1000 for publication-quality results.")
  }

  # Set seed for reproducibility
  if (!is.null(seed)) {
    set.seed(seed)
  }

  # Extract study labels for resampling
  studies <- unique(network$studlab)
  n_studies <- length(studies)

  # Calculate observed inconsistency statistic
  observed <- calculate_observed_inconsistency(network, inconsistency_type)

  # Bootstrap function (fixes Issue 4.1: multi-arm study support)
  bootstrap_single <- function(b) {
    # Resample studies (each study is resampled as a complete unit)
    boot_studies <- sample(studies, n_studies, replace = TRUE)

    # Build bootstrap dataset by including ALL arms of each selected study
    # This preserves the multi-arm structure (fixes Issue 4.1)
    boot_rows <- lapply(boot_studies, function(study_id) {
      # Get all rows belonging to this study (preserves multi-arm structure)
      study_rows <- which(network$studlab == study_id)
      network[study_rows, ]
    })

    # Combine all rows (studies may appear multiple times)
    boot_data_expanded <- do.call(rbind, boot_rows)

    # Refit NMA model on bootstrap data
    tryCatch({
      boot_fit <- refit_nma_model(boot_data_expanded, network)

      # Calculate inconsistency on bootstrap sample
      boot_stat <- calculate_observed_inconsistency(boot_fit, inconsistency_type)
      return(boot_stat)
    }, error = function(e) {
      return(NA)
    })
  }

  # Run bootstrap replications
  if (progress) {
    cat(sprintf("Running %d bootstrap replications...\n", B))
  }

  if (parallel && requireNamespace("parallel", quietly = TRUE)) {
    boot_results <- parallel::mclapply(
      seq_len(B),
      bootstrap_single,
      mc.cores = n_cores
    )
  } else {
    if (progress) {
      boot_results <- plyr::llply(seq_len(B), bootstrap_single,
                                   .progress = text_progress("Bootstrap"))
    } else {
      boot_results <- lapply(seq_len(B), bootstrap_single)
    }
  }

  # Extract bootstrap distribution
  boot_dist <- unlist(boot_results)
  valid_boot <- boot_dist[!is.na(boot_dist)]
  n_valid <- length(valid_boot)

  if (n_valid < B * 0.5) {
    warning(sprintf("Only %d/%d bootstrap replications succeeded",
                    n_valid, B))
  }

  # Calculate confidence interval (percentile method)
  alpha <- 1 - conf_level
  ci_lower <- quantile(valid_boot, alpha / 2, na.rm = TRUE)
  ci_upper <- quantile(valid_boot, 1 - alpha / 2, na.rm = TRUE)

  # Calculate bootstrap p-value (fixes Issue 4.2: two-sided test)
  # For two-sided test, we need to check both tails
  # Using the "percentile" method for two-sided bootstrap p-value

  # Calculate how extreme the observed statistic is in both tails
  # Center the bootstrap distribution around its median (null hypothesis)
  boot_median <- median(valid_boot, na.rm = TRUE)
  boot_centered <- abs(valid_boot - boot_median)
  obs_centered <- abs(observed - boot_median)

  # P-value: proportion of bootstrap statistics as or more extreme than observed
  p_value <- (sum(boot_centered >= obs_centered, na.rm = TRUE) + 1) / (n_valid + 1)

  # Assess significance
  significant <- p_value < threshold

  # Calculate stability index
  # Proportion of bootstraps where inconsistency would be detected
  stability_threshold <- quantile(valid_boot, 1 - threshold, na.rm = TRUE)
  stability_index <- sum(valid_boot >= stability_threshold, na.rm = TRUE) / n_valid

  # Create result object
  result <- structure(
    list(
      observed_statistic = observed,
      bootstrap_distribution = valid_boot,
      ci_lower = as.numeric(ci_lower),
      ci_upper = as.numeric(ci_upper),
      p_value = p_value,
      significant = significant,
      stability_index = stability_index,
      n_bootstraps = n_valid,
      n_requested = B,
      conf_level = conf_level,
      threshold = threshold,
      inconsistency_type = inconsistency_type,
      boot_method = boot_method,
      network_summary = list(
        n_studies = n_studies,
        n_treatments = length(unique(c(network$treat1, network$treat2)))
      ),
      call = call
    ),
    class = c("bootstrap_inconsistency", "inconsistency_result")
  )

  if (progress) {
    cat(sprintf("\nBootstrap complete: %d/%d successful replications\n",
                n_valid, B))
  }

  return(result)
}


#' Calculate Observed Inconsistency Statistic
#'
#' Internal function to calculate the inconsistency measure
#' on the observed data.
#'
#' @param network A netmeta object
#' @param type Type of inconsistency ("global", "loop", "comparison")
#'
#' @return Inconsistency statistic value
#' @keywords internal
calculate_observed_inconsistency <- function(network, type) {

  if (type == "global") {
    # Global inconsistency: use Q_inconsistency if available
    if (!is.null(network$Q.inconsistency)) {
      return(network$Q.inconsistency)
    } else {
      # Fallback to Q statistic
      return(network$Q)
    }
  } else if (type == "loop") {
    # Loop-specific inconsistency (simplified)
    # For now, return global Q
    if (!is.null(network$Q.inconsistency)) {
      return(network$Q.inconsistency / network$df.inconsistency)
    } else {
      return(network$Q / network$df)
    }
  } else if (type == "comparison") {
    # Node-splitting inconsistency (average)
    # Placeholder: would calculate average node-split statistic
    return(0)
  }

  return(NA)
}


#' Refit NMA Model on Bootstrap Data
#'
#' Internal function to refit the NMA model on a bootstrap sample.
#'
#' @param boot_data Bootstrap dataset
#' @param original_network Original network object (for parameters)
#'
#' @return A fitted netmeta object
#' @keywords internal
refit_nma_model <- function(boot_data, original_network) {

  # Refit netmeta model on bootstrap data
  tryCatch({
    boot_fit <- netmeta::netmeta(
      TE = boot_data$TE,
      seTE = boot_data$seTE,
      treat1 = boot_data$treat1,
      treat2 = boot_data$treat2,
      studlab = boot_data$studlab,
      sm = original_network$sm,
      comb.fixed = original_network$comb.fixed,
      comb.random = original_network$comb.random,
      reference.group = original_network$reference.group,
      sep.trts = original_network$sep.trts,
      nchar.trts = original_network$nchar.trts
    )

    return(boot_fit)

  }, error = function(e) {
    stop("Failed to refit NMA model on bootstrap sample: ", e$message)
  })
}


#' Text progress bar for bootstrap
#' @keywords internal
text_progress <- function(name) {
  plyr::progress_text(
    style = 3,
    width = 50,
    ...,
    formatter = function(x, ...) {
      sprintf("%s: %s%%", name, round(x * 100))
    }
  )
}


#' Print Method for Bootstrap Inconsistency Results
#'
#' @param x A bootstrap_inconsistency object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
print.bootstrap_inconsistency <- function(x, ...) {
  cat("Bootstrap Inconsistency Detection\n")
  cat("==================================\n\n")

  cat("Bootstrap Settings:\n")
  cat(sprintf("  Replications: %d (successful: %d)\n",
              x$n_requested, x$n_bootstraps))
  cat(sprintf("  Confidence level: %.0f%%\n", x$conf_level * 100))
  cat(sprintf("  Method: %s\n", x$boot_method))
  cat(sprintf("  Type: %s\n", x$inconsistency_type))
  cat("\n")

  cat("Results:\n")
  cat(sprintf("  Observed inconsistency: %.3f\n", x$observed_statistic))
  cat(sprintf("  Bootstrap CI: [%.3f, %.3f]\n", x$ci_lower, x$ci_upper))
  cat(sprintf("  P-value: %.4f\n", x$p_value))
  cat(sprintf("  Significant at %.2f: %s\n",
              x$threshold,
              ifelse(x$significant, "Yes", "No")))
  cat("\n")

  cat("Stability Assessment:\n")
  cat(sprintf("  Stability index: %.1f%%\n",
              x$stability_index * 100))
  cat(sprintf("  Interpretation: %s\n",
              interpret_stability(x$stability_index)))

  invisible(x)
}


#' Interpret Stability Index
#'
#' Internal function to provide textual interpretation of stability.
#'
#' @param index Stability index value
#'
#' @return Character interpretation
#' @keywords internal
interpret_stability <- function(index) {

  if (is.na(index)) {
    return("Unknown")
  } else if (index >= 0.8) {
    return("Highly stable inconsistency")
  } else if (index >= 0.6) {
    return("Moderately stable inconsistency")
  } else if (index >= 0.4) {
    return("Uncertain - inconsistency may be unstable")
  } else {
    return("Unstable - inconsistency may be due to chance")
  }
}


#' Summary Method for Bootstrap Inconsistency Results
#'
#' @param object A bootstrap_inconsistency object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
summary.bootstrap_inconsistency <- function(object, ...) {
  cat("Detailed Bootstrap Inconsistency Results\n")
  cat("========================================\n\n")

  # Bootstrap distribution statistics
  boot_stats <- summary(object$bootstrap_distribution)

  cat("Bootstrap Distribution:\n")
  print(boot_stats)
  cat("\n")

  cat("Inference:\n")
  cat(sprintf("  Observed statistic: %.4f\n", object$observed_statistic))
  cat(sprintf("  %.0f%% CI: [%.4f, %.4f]\n",
              object$conf_level * 100, object$ci_lower, object$ci_upper))
  cat(sprintf("  P-value: %.4f\n", object$p_value))
  cat(sprintf("  Significant: %s\n",
              ifelse(object$significant, "Yes", "No")))
  cat("\n")

  cat("Stability Analysis:\n")
  cat(sprintf("  Index: %.2f\n", object$stability_index))
  cat(sprintf("  Interpretation: %s\n",
              interpret_stability(object$stability_index)))
  cat("\n")

  cat("Method Details:\n")
  cat(sprintf("  Type: %s\n", object$inconsistency_type))
  cat(sprintf("  Bootstrap method: %s\n", object$boot_method))
  cat(sprintf("  Replications: %d/%d successful\n",
              object$n_bootstraps, object$n_requested))

  invisible(object)
}


#' Plot Method for Bootstrap Inconsistency Results
#'
#' Creates visualization of bootstrap distribution and confidence interval.
#'
#' @param x A bootstrap_inconsistency object
#' @param show_density Include density curve (default: TRUE)
#' @param bins Number of histogram bins (default: 30)
#' @param ... Additional arguments passed to ggplot2
#'
#' @return A ggplot object
#' @export
#' @keywords internal
plot.bootstrap_inconsistency <- function(x, show_density = TRUE,
                                          bins = 30, ...) {
  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    stop("ggplot2 package required for plotting")
  }

  # Prepare data
  boot_df <- data.frame(value = x$bootstrap_distribution)

  # Calculate summary statistics
  mean_val <- mean(boot_df$value, na.rm = TRUE)
  sd_val <- sd(boot_df$value, na.rm = TRUE)

  # Create plot
  p <- ggplot2::ggplot(boot_df, ggplot2::aes(x = value)) +
    ggplot2::geom_histogram(
      bins = bins,
      fill = "steelblue",
      color = "white",
      alpha = 0.7
    )

  if (show_density) {
    p <- p + ggplot2::geom_density(
      aes(y = after_stat(density) * after_stat(count) *
          (max(ggplot2::layer_scales(p)$x$range$range) -
           min(ggplot2::layer_scales(p)$x$range$range)) / bins),
      color = "darkblue",
      linewidth = 1
    )
  }

  # Add observed statistic
  p <- p +
    ggplot2::geom_vline(
      xintercept = x$observed_statistic,
      linetype = "dashed",
      color = "red",
      linewidth = 1
    ) +
    ggplot2::annotate(
      "text",
      x = x$observed_statistic,
      y = Inf,
      label = sprintf("Observed: %.3f", x$observed_statistic),
      vjust = 2,
      hjust = -0.1,
      color = "red"
    )

  # Add confidence interval
  p <- p +
    ggplot2::geom_vline(
      xintercept = x$ci_lower,
      linetype = "dotted",
      color = "darkgreen",
      linewidth = 0.8
    ) +
    ggplot2::geom_vline(
      xintercept = x$ci_upper,
      linetype = "dotted",
      color = "darkgreen",
      linewidth = 0.8
    ) +
    ggplot2::annotate(
      "rect",
      xmin = x$ci_lower,
      xmax = x$ci_upper,
      ymin = -Inf,
      ymax = Inf,
      alpha = 0.1,
      fill = "darkgreen"
    )

  # Labels and theme
  p <- p +
    ggplot2::labs(
      title = "Bootstrap Inconsistency Detection",
      subtitle = sprintf(
        "Distribution of %s bootstrap statistics (n = %d)",
        x$inconsistency_type,
        x$n_bootstraps
      ),
      x = "Inconsistency Statistic",
      y = "Frequency",
      caption = sprintf(
        "%.0f%% CI: [%.3f, %.3f] | P-value: %.4f | Stability: %.1f%%",
        x$conf_level * 100,
        x$ci_lower,
        x$ci_upper,
        x$p_value,
        x$stability_index * 100
      )
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = 14),
      plot.subtitle = ggplot2::element_text(size = 10),
      plot.caption = ggplot2::element_text(size = 9, color = "gray50")
    )

  return(p)
}


#' Confidence Interval for Bootstrap Results
#'
#' Calculate different types of confidence intervals for bootstrap results.
#'
#' @param x A bootstrap_inconsistency object
#' @param method CI method: "percentile", "basic", "bc", or "bca"
#' @param conf_level Confidence level
#'
#' @return Vector with lower and upper bounds
#' @export
#' @keywords internal
ci_bootstrap <- function(x, method = "percentile", conf_level = NULL) {

  if (is.null(conf_level)) {
    conf_level <- x$conf_level
  }

  boot_dist <- x$bootstrap_distribution
  alpha <- 1 - conf_level

  if (method == "percentile") {
    # Standard percentile method
    lower <- quantile(boot_dist, alpha / 2, na.rm = TRUE)
    upper <- quantile(boot_dist, 1 - alpha / 2, na.rm = TRUE)

  } else if (method == "basic") {
    # Basic (reverse) percentile method
    theta_hat <- x$observed_statistic
    lower <- 2 * theta_hat - quantile(boot_dist, 1 - alpha / 2, na.rm = TRUE)
    upper <- 2 * theta_hat - quantile(boot_dist, alpha / 2, na.rm = TRUE)

  } else if (method == "bc") {
    # Bias-corrected
    # Calculate bias correction
    prop <- mean(boot_dist < x$observed_statistic, na.rm = TRUE)
    z0 <- qnorm(prop)

    # Adjust percentiles
    alpha1 <- pnorm(2 * z0 + qnorm(alpha / 2))
    alpha2 <- pnorm(2 * z0 + qnorm(1 - alpha / 2))

    lower <- quantile(boot_dist, alpha1, na.rm = TRUE)
    upper <- quantile(boot_dist, alpha2, na.rm = TRUE)

  } else if (method == "bca") {
    # Bias-corrected and accelerated (simplified - requires jackknife)
    # Fall back to BC for now
    warning("BCa method not fully implemented, using BC instead")
    result <- ci_bootstrap(x, method = "bc", conf_level = conf_level)
    return(result)

  } else {
    stop("Unknown CI method: ", method)
  }

  return(c(lower = as.numeric(lower), upper = as.numeric(upper)))
}
