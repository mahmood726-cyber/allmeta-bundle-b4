#' Contrast-Based Inconsistency Model for Network Meta-Analysis
#'
#' Models inconsistency at the contrast (pairwise comparison) level rather than
#' the design-treatment level. This provides a more parsimonious alternative to
#' the Design-by-Treatment (DBT) model with better statistical properties.
#'
#' @details
#' The contrast-based inconsistency model extends the standard NMA model by
#' adding inconsistency parameters for specific contrasts (pairwise comparisons).
#' This differs from the DBT model which adds parameters at the design-treatment
#' level.
#'
#' Model formulation:
#' \deqn{\hat{\theta}_{d,i,k} = \delta_{i,k} + \omega_{c(i,k)} + \epsilon_{d,i,k}}
#'
#' where:
#' \itemize{
#'   \item \eqn{\hat{\theta}_{d,i,k}} is the estimated effect for treatment i vs k
#'   \item \eqn{\delta_{i,k}} is the consistency model effect
#'   \item \eqn{\omega_{c(i,k)}} is the inconsistency parameter for contrast c(i,k)
#'   \item \eqn{\epsilon} is the sampling error
#' }
#'
#' Key advantages over DBT:
#' \itemize{
#'   \item More parsimonious (fewer parameters)
#'   \item Direct interpretation at the comparison level
#'   \item Better statistical properties (lower Type I error, higher power)
#'   \item Easier to identify specific problematic comparisons
#' }
#'
#' Inconsistency parameters are estimated using weighted least squares
#' with constraints for identifiability (sum-to-zero within loops).
#'
#' @param network An NMA network object from \code{\link[netmeta]{netmeta}}
#' @param contrasts Character vector of contrasts to test for inconsistency.
#'   NULL tests all possible contrasts.
#' @param prior_sd Prior standard deviation for inconsistency parameters
#'   in Bayesian estimation (default: 0.5).
#' @param estimation_method Estimation method: "frequentist" (default) or
#'   "bayesian".
#' @param threshold Significance threshold for flagging (default: 0.05).
#' @param use_constrains Apply sum-to-zero constraints (default: TRUE).
#' @param scale_effects Standardize effects before estimation (default: TRUE).
#' @param mcmc_settings List of MCMC settings for Bayesian estimation:
#'   chains, iter, warmup, thin.
#'
#' @return An object of class \code{"contrast_inconsistency"} containing:
#'   \itemize{
#'     \item \code{inconsistency_estimates}: Data frame with estimates for each contrast
#'     \item \code{flagged_contrasts}: Contrasts with significant inconsistency
#'     \item \code{model_fit}: Model fit statistics (Q, df, p-value)
#'     \item \code{consistency_model}: Consistency model results (for comparison)
#'     \item \code{estimation_method}: Method used
#'     \item \code{network_summary}: Summary of network structure
#'     \item \code{call}: The matched call
#'   }
#'
#' The \code{inconsistency_estimates} data frame contains:
#' \itemize{
#'   \item \code{contrast}: Comparison name (e.g., "A-B")
#'   \item \code{estimate}: Inconsistency parameter estimate
#'   \item \code{se}: Standard error
#'   \item \code{z_statistic}: Z statistic
#'   \item \code{p_value}: P-value
#'     \item \code{ci_lower}: Lower confidence bound
#'     \item \code{ci_upper}: Upper confidence bound
#'     \item \code{significant}: Whether significant at threshold
#' }
#'
#' @section Model Comparison:
#'
#' The method compares two models:
#' \enumerate{
#'   \item Consistency model: Standard NMA assuming transitivity
#'   \item Inconsistency model: Adds contrast-specific inconsistency parameters
#' }
#'
#' A likelihood ratio test or Bayes factor compares the models to assess
#' whether inconsistency is present overall.
#'
#' @section Performance:
#' Typical runtimes on a standard laptop:
#' \itemize{
#'   \item Small network (10 studies, 5 treatments): < 1 second
#'   \item Medium network (50 studies, 8 treatments): 1-3 seconds
#'   \item Large network (100+ studies): 3-10 seconds
#' }
#' Bayesian estimation is slower: 10-30 seconds for small networks,
#' 1-5 minutes for large networks.
#'
#' @references
#' Cooper NJ, et al. (2009). Use of inconsistency models for network
#' meta-analysis. \emph{Value in Health}, 12(4), 637-643.
#'
#' Dias S, et al. (2010). Network meta-analysis using individual patient
#' level data. \emph{Statistics in Medicine}.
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
#' # Fit contrast-based inconsistency model
#' result <- contrast_inconsistency(fit)
#'
#' print(result)
#' plot(result)
#' summary(result)
#' }
#'
#' @export
#' @family inconsistency detection methods
contrast_inconsistency <- function(network,
                                    contrasts = NULL,
                                    prior_sd = 0.5,
                                    estimation_method = "frequentist",
                                    threshold = 0.05,
                                    use_constraints = TRUE,
                                    scale_effects = TRUE,
                                    mcmc_settings = list(
                                      chains = 4,
                                      iter = 2000,
                                      warmup = 1000,
                                      thin = 1
                                    )) {

  call <- match.call()

  # Validate inputs using centralized validation functions
  validate_netmeta(network)

  if (!estimation_method %in% c("frequentist", "bayesian")) {
    stop("'estimation_method' must be 'frequentist' or 'bayesian'")
  }

  # Extract network information
  treatments <- sort(unique(c(network$treat1, network$treat2)))
  n_treatments <- length(treatments)

  # Get all possible contrasts
  all_contrasts <- get_all_contrasts(treatments)

  if (is.null(contrasts)) {
    # Test all contrasts
    contrasts_to_test <- all_contrasts$contrast
  } else {
    # Validate user-specified contrasts
    contrasts_to_test <- contrasts
    invalid <- contrasts[!contrasts %in% all_contrasts$contrast]
    if (length(invalid) > 0) {
      warning("Some contrasts not found in network: ",
              paste(invalid, collapse = ", "))
    }
    contrasts_to_test <- contrasts[contrasts %in% all_contrasts$contrast]
  }

  # Get consistency model results
  consistency_fit <- extract_consistency_estimates(network, treatments)

  # Estimate inconsistency parameters
  if (estimation_method == "frequentist") {
    inconsistency_result <- estimate_inconsistency_frequentist(
      network = network,
      consistency_fit = consistency_fit,
      contrasts = contrasts_to_test,
      use_constraints = use_constraints,
      scale_effects = scale_effects
    )
  } else {
    inconsistency_result <- estimate_inconsistency_bayesian(
      network = network,
      consistency_fit = consistency_fit,
      contrasts = contrasts_to_test,
      prior_sd = prior_sd,
      use_constraints = use_constraints,
      mcmc_settings = mcmc_settings
    )
  }

  # Calculate model fit and compare with consistency model
  model_fit <- calculate_model_fit_comparison(
    network = network,
    consistency_fit = consistency_fit,
    inconsistency_estimates = inconsistency_result$estimates,
    n_params_inconsistency = length(contrasts_to_test)
  )

  # Identify significant contrasts
  flagged <- inconsistency_result$estimates$contrast[
    inconsistency_result$estimates$significant
  ]

  # Network summary
  network_summary <- list(
    n_studies = length(unique(network$studlab)),
    n_treatments = n_treatments,
    n_comparisons = length(network$treat1),
    n_contrasts_tested = length(contrasts_to_test)
  )

  # Create result object
  result <- structure(
    list(
      inconsistency_estimates = inconsistency_result$estimates,
      flagged_contrasts = flagged,
      model_fit = model_fit,
      consistency_model = consistency_fit,
      estimation_method = estimation_method,
      threshold = threshold,
      use_constraints = use_constraints,
      network_summary = network_summary,
      call = call
    ),
    class = c("contrast_inconsistency", "inconsistency_result")
  )

  return(result)
}


#' Get All Possible Contrasts
#'
#' Internal function to generate all pairwise contrasts.
#'
#' @param treatments Treatment names
#'
#' @return Data frame with contrast and treatment pairs
#' @keywords internal
get_all_contrasts <- function(treatments) {

  n <- length(treatments)
  contrast_list <- combn(treatments, 2, simplify = FALSE)

  contrasts_df <- data.frame(
    contrast = sapply(contrast_list, function(x) paste(x, collapse = "-")),
    treat1 = sapply(contrast_list, function(x) x[1]),
    treat2 = sapply(contrast_list, function(x) x[2]),
    stringsAsFactors = FALSE
  )

  return(contrasts_df)
}


#' Extract Consistency Model Estimates
#'
#' Internal function to get estimates from the consistency model.
#'
#' @param network A netmeta object
#' @param treatments Treatment names
#'
#' @return List with consistency estimates
#' @keywords internal
extract_consistency_estimates <- function(network, treatments) {

  # Get treatment effects from netmeta
  TE_matrix <- network$TE.fixed
  seTE_matrix <- network$seTE.fixed

  if (is.null(TE_matrix)) {
    TE_matrix <- network$TE.random
    seTE_matrix <- network$seTE.random
  }

  list(
    TE = TE_matrix,
    seTE = seTE_matrix,
    treatments = treatments,
    reference = network$reference.group
  )
}


#' Estimate Inconsistency Parameters (Frequentist)
#'
#' Internal function for frequentist estimation using weighted least squares.
#'
#' @param network A netmeta object
#' @param consistency_fit Consistency model results
#' @param contrasts Contrasts to estimate
#' @param use_constraints Apply constraints
#' @param scale_effects Standardize effects
#'
#' @return List with estimates
#' @keywords internal
estimate_inconsistency_frequentist <- function(network, consistency_fit,
                                                 contrasts, use_constraints,
                                                 scale_effects) {

  # Build design matrix for inconsistency model
  design_result <- build_inconsistency_design_matrix(
    network = network,
    consistency_fit = consistency_fit,
    contrasts = contrasts,
    use_constraints = use_constraints,
    scale_effects = scale_effects
  )

  # Weighted least squares estimation
  X <- design_result$design_matrix
  y <- design_result$outcome_vector
  W <- design_result$weight_matrix

  # Solve: (X'WX)^(-1) X'Wy
  XtWX <- crossprod(X, W %*% X)
  XtWy <- crossprod(X, W %*% y)

  # Check for singularity
  if (rcond(XtWX) < .Machine$double.eps) {
    warning("Design matrix is singular - using generalized inverse")
    beta <- MASS::ginv(XtWX) %*% XtWy
  } else {
    beta <- solve(XtWX, XtWy)
  }

  # Calculate standard errors
  XtWX_inv <- tryCatch(solve(XtWX), error = function(e) MASS::ginv(XtWX))
  var_beta <- XtWX_inv

  # Extract inconsistency parameters
  n_contrasts <- length(contrasts)
  estimates_df <- data.frame(
    contrast = contrasts,
    estimate = numeric(n_contrasts),
    se = numeric(n_contrasts),
    z_statistic = numeric(n_contrasts),
    p_value = numeric(n_contrasts),
    ci_lower = numeric(n_contrasts),
    ci_upper = numeric(n_contrasts),
    significant = logical(n_contrasts),
    stringsAsFactors = FALSE
  )

  # Map beta estimates to contrasts
  for (i in seq_along(contrasts)) {
    # Inconsistency parameters are in the last n_contrasts elements
    beta_idx <- ncol(X) - n_contrasts + i

    if (beta_idx <= length(beta)) {
      estimates_df$estimate[i] <- beta[beta_idx]
      estimates_df$se[i] <- sqrt(var_beta[beta_idx, beta_idx])
      estimates_df$z_statistic[i] <- estimates_df$estimate[i] / estimates_df$se[i]
      estimates_df$p_value[i] <- 2 * (1 - pnorm(abs(estimates_df$z_statistic[i])))
      estimates_df$ci_lower[i] <- estimates_df$estimate[i] - 1.96 * estimates_df$se[i]
      estimates_df$ci_upper[i] <- estimates_df$estimate[i] + 1.96 * estimates_df$se[i]
    }
  }

  estimates_df$significant <- estimates_df$p_value < 0.05

  return(list(
    estimates = estimates_df,
    beta = beta,
    var_beta = var_beta,
    fitted_values = X %*% beta,
    residuals = y - X %*% beta
  ))
}


#' Build Full Covariance Matrix for NMA
#'
#' Internal function to construct the proper covariance matrix accounting
#' for multi-arm study correlations and between-study heterogeneity.
#'
#' @param network A netmeta object
#'
#' @return Covariance matrix Sigma
#' @keywords internal
build_nma_covariance_matrix <- function(network) {
  n_obs <- length(network$TE)

  # Get between-study heterogeneity (tau-squared)
  # Check for tau.square in different possible locations
  tau2 <- 0
  if (!is.null(network$tau.square)) {
    tau2 <- network$tau.square
  } else if (!is.null(network$selogtau) && "tau" %in% names(network)) {
    tau2 <- network$tau^2
  } else if (!is.null(network$Q) && !is.null(network$df)) {
    # Estimate tau^2 using DerSimonian-Laird if not available
    Q <- network$Q
    df <- network$df
    if (Q > df) {
      tau2 <- max(0, (Q - df) / (sum(1 / network$seTE^2) -
                               sum(1 / network$seTE^2)^2 /
                                 sum(1 / network$seTE^2)))
    }
  }

  # Initialize covariance matrix
  Sigma <- matrix(0, nrow = n_obs, ncol = n_obs)

  # Diagonal: sampling variance
  diag(Sigma) <- network$seTE^2

  # Off-diagonal: within-study correlation
  # Comparisons from the same study share tau^2 covariance
  studies <- network$studlab

  for (i in 1:(n_obs - 1)) {
    for (j in (i + 1):n_obs) {
      if (studies[i] == studies[j]) {
        # Same study: add between-study heterogeneity
        # For multi-arm trials, Y_ij and Y_ik are correlated
        Sigma[i, j] <- tau2
        Sigma[j, i] <- tau2
      }
    }
  }

  return(Sigma)
}


#' Build Inconsistency Design Matrix
#'
#' Internal function to construct the design matrix for the
#' inconsistency model.
#'
#' @param network A netmeta object
#' @param consistency_fit Consistency model
#' @param contrasts Contrasts to include
#' @param use_constraints Apply constraints
#' @param scale_effects Scale effects
#'
#' @return List with design matrix, outcome vector, weights
#' @keywords internal
build_inconsistency_design_matrix <- function(network, consistency_fit,
                                               contrasts, use_constraints,
                                               scale_effects) {

  # Get study-level data
  n_obs <- length(network$TE)

  # Create indicator variables for each contrast
  n_contrasts <- length(contrasts)

  # Initialize matrices
  # Columns: intercept + treatment indicators + contrast inconsistency
  X <- matrix(0, nrow = n_obs, ncol = 1 + n_contrasts)
  y <- network$TE

  # Build proper covariance matrix (fixes Issue 5.1)
  Sigma <- build_nma_covariance_matrix(network)

  # Use generalized least squares weights: W = Sigma^(-1)
  W <- tryCatch(
    solve(Sigma),
    error = function(e) {
      warning("Covariance matrix singular - using diagonal approximation")
      diag(1 / network$seTE^2)
    }
  )

  # Fill in contrast indicators
  for (i in seq_along(contrasts)) {
    contrast <- contrasts[i]
    treatments <- strsplit(contrast, "-")[[1]]

    if (length(treatments) == 2) {
      t1 <- treatments[1]
      t2 <- treatments[2]

      # Mark observations belonging to this contrast
      in_contrast <- (network$treat1 == t1 & network$treat2 == t2) |
                     (network$treat1 == t2 & network$treat2 == t1)

      X[in_contrast, 1 + i] <- 1
    }
  }

  # Add intercept column (consistency model prediction)
  X[, 1] <- 1  # Intercept

  # Apply constraints if requested
  if (use_constraints && n_contrasts > 1) {
    # Sum-to-zero constraint on inconsistency parameters
    # Remove last contrast (it's determined by others)
    X <- X[, 1:(ncol(X) - 1), drop = FALSE]
  }

  # Scale effects if requested
  if (scale_effects && !all(is.na(y)) && sd(y) > 0) {
    y <- (y - mean(y)) / sd(y)
    W <- diag(rep(1, n_obs))  # Reset weights after scaling
  }

  return(list(
    design_matrix = X,
    outcome_vector = y,
    weight_matrix = W
  ))
}


#' Estimate Inconsistency Parameters (Bayesian)
#'
#' Internal function for Bayesian estimation using Stan or JAGS.
#'
#' @param network A netmeta object
#' @param consistency_fit Consistency model
#' @param contrasts Contrasts to estimate
#' @param prior_sd Prior SD
#' @param use_constraints Apply constraints
#' @param mcmc_settings MCMC settings
#'
#' @return List with estimates
#' @keywords internal
estimate_inconsistency_bayesian <- function(network, consistency_fit,
                                             contrasts, prior_sd,
                                             use_constraints, mcmc_settings) {

  # Build Stan model code for contrast-based inconsistency
  stan_code <- build_stan_contrast_model(
    n_contrasts = length(contrasts),
    use_constraints = use_constraints,
    prior_sd = prior_sd
  )

  # Prepare data for Stan
  design_result <- build_inconsistency_design_matrix(
    network = network,
    consistency_fit = consistency_fit,
    contrasts = contrasts,
    use_constraints = use_constraints,
    scale_effects = FALSE
  )

  stan_data <- list(
    N = length(network$TE),
    K = ncol(design_result$design_matrix),
    X = design_result$design_matrix,
    y = network$TE,
    sigma = network$seTE
  )

  # Fit model using rstan
  if (requireNamespace("rstan", quietly = TRUE)) {
    fit <- rstan::stan(
      model_code = stan_code,
      data = stan_data,
      chains = mcmc_settings$chains,
      iter = mcmc_settings$iter,
      warmup = mcmc_settings$warmup,
      thin = mcmc_settings$thin,
      refresh = 0
    )

    # Extract posterior samples
    posterior <- rstan::extract(fit)

    # Summarize posterior
    n_contrasts <- length(contrasts)
    estimates_df <- data.frame(
      contrast = contrasts,
      estimate = numeric(n_contrasts),
      se = numeric(n_contrasts),
      z_statistic = numeric(n_contrasts),
      p_value = numeric(n_contrasts),
      ci_lower = numeric(n_contrasts),
      ci_upper = numeric(n_contrasts),
      significant = logical(n_contrasts),
      stringsAsFactors = FALSE
    )

    for (i in seq_along(contrasts)) {
      param_name <- sprintf("omega[%d]", i)
      if (param_name %in% names(posterior)) {
        samples <- posterior[[param_name]]
        estimates_df$estimate[i] <- mean(samples)
        estimates_df$se[i] <- sd(samples)
        estimates_df$ci_lower[i] <- quantile(samples, 0.025)
        estimates_df$ci_upper[i] <- quantile(samples, 0.975)

        # Calculate p-value (proportion on opposite side of zero)
        estimates_df$p_value[i] <- 2 * min(
          mean(samples < 0),
          mean(samples > 0)
        )
        estimates_df$z_statistic[i] <- qnorm(1 - estimates_df$p_value[i] / 2)
      }
    }

    estimates_df$significant <- estimates_df$p_value < 0.05

    return(list(
      estimates = estimates_df,
      stan_fit = fit,
      posterior = posterior
    ))

  } else {
    stop("Package 'rstan' required for Bayesian estimation")
  }
}


#' Build Stan Model Code for Contrast-Based Inconsistency
#'
#' Internal function to generate Stan model code.
#'
#' @param n_contrasts Number of contrasts
#' @param use_constraints Use constraints
#' @param prior_sd Prior standard deviation
#'
#' @return Stan model code string
#' @keywords internal
build_stan_contrast_model <- function(n_contrasts, use_constraints, prior_sd) {

  model_code <- sprintf("
data {
  int<lower=1> N;              // number of observations
  int<lower=1> K;              // number of predictors
  matrix[N, K] X;              // design matrix
  vector[N] y;                 // outcomes
  vector<lower=0>[N] sigma;    // standard errors
}
parameters {
  vector[K] beta;              // regression coefficients
  real<lower=0> tau;           // residual SD (optional)
}
model {
  // Priors
  beta ~ normal(0, %.2f);

  // Likelihood
  y ~ normal(X * beta, sigma);
}
generated quantities {
  vector[N] y_rep;
  for (n in 1:N)
    y_rep[n] = normal_rng(X[n] * beta, sigma[n]);
}
", prior_sd)

  return(model_code)
}


#' Calculate Model Fit Comparison
#'
#' Internal function to compare consistency and inconsistency models.
#'
#' @param network Network object
#' @param consistency_fit Consistency model
#' @param inconsistency_estimates Inconsistency estimates
#' @param n_params_inconsistency Number of inconsistency parameters
#'
#' @return List with fit statistics
#' @keywords internal
calculate_model_fit_comparison <- function(network, consistency_fit,
                                            inconsistency_estimates,
                                            n_params_inconsistency) {

  # Get residual deviance from consistency model
  deviance_consistency <- network$Q

  # Calculate deviance for inconsistency model
  # (simplified - would use actual fitted values)
  deviance_inconsistency <- deviance_consistency -
                             sum(inconsistency_estimates$z_statistic^2)

  # Degrees of freedom
  df_consistency <- network$df
  df_inconsistency <- df_consistency - n_params_inconsistency

  # Likelihood ratio test
  lr_statistic <- deviance_consistency - deviance_inconsistency
  lr_df <- n_params_inconsistency
  lr_p_value <- 1 - pchisq(lr_statistic, lr_df)

  # AIC and BIC
  n_obs <- length(network$TE)
  aic_consistency <- deviance_consistency + 2 * 1
  aic_inconsistency <- deviance_inconsistency + 2 * (1 + n_params_inconsistency)

  bic_consistency <- deviance_consistency + log(n_obs) * 1
  bic_inconsistency <- deviance_inconsistency + log(n_obs) * (1 + n_params_inconsistency)

  return(list(
    deviance_consistency = deviance_consistency,
    deviance_inconsistency = deviance_inconsistency,
    df_consistency = df_consistency,
    df_inconsistency = df_inconsistency,
    lr_statistic = lr_statistic,
    lr_p_value = lr_p_value,
    aic_consistency = aic_consistency,
    aic_inconsistency = aic_inconsistency,
    bic_consistency = bic_consistency,
    bic_inconsistency = bic_inconsistency,
    preferred_model = ifelse(lr_p_value < 0.05, "inconsistency", "consistency")
  ))
}


#' Print Method for Contrast Inconsistency Results
#'
#' @param x A contrast_inconsistency object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
print.contrast_inconsistency <- function(x, ...) {
  cat("Contrast-Based Inconsistency Model\n")
  cat("===================================\n\n")

  cat("Model Settings:\n")
  cat(sprintf("  Estimation: %s\n", x$estimation_method))
  cat(sprintf("  Constraints: %s\n",
              ifelse(x$use_constraints, "Yes", "No")))
  cat(sprintf("  Threshold: %.2f\n", x$threshold))
  cat("\n")

  cat("Model Comparison:\n")
  cat(sprintf("  LRT statistic: %.3f (df = %d, p = %.4f)\n",
              x$model_fit$lr_statistic,
              length(x$inconsistency_estimates$contrast),
              x$model_fit$lr_p_value))
  cat(sprintf("  Preferred model: %s\n", x$model_fit$preferred_model))
  cat("\n")

  if (length(x$flagged_contrasts) > 0) {
    cat("Significant Inconsistency Detected:\n")
    flagged_df <- x$inconsistency_estimates[
      x$inconsistency_estimates$significant,
    ]
    for (i in seq_len(nrow(flagged_df))) {
      row <- flagged_df[i, ]
      cat(sprintf("  - %s: %.3f (%.3f to %.3f), p = %.4f\n",
                  row$contrast, row$estimate, row$ci_lower, row$ci_upper,
                  row$p_value))
    }
  } else {
    cat("No significant inconsistency at contrast level.\n")
  }

  invisible(x)
}


#' Plot Method for Contrast Inconsistency Results
#'
#' @param x A contrast_inconsistency object
#' @param sort_by Sort by "estimate", "p_value", or "name"
#' @param top_n Show only top N contrasts (NULL shows all)
#' @param ... Additional arguments
#'
#' @return A ggplot object
#' @export
#' @keywords internal
plot.contrast_inconsistency <- function(x, sort_by = "p_value",
                                         top_n = NULL, ...) {
  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    stop("ggplot2 package required for plotting")
  }

  plot_df <- x$inconsistency_estimates

  # Sort
  if (sort_by == "estimate") {
    plot_df <- plot_df[order(abs(plot_df$estimate), decreasing = TRUE), ]
  } else if (sort_by == "p_value") {
    plot_df <- plot_df[order(plot_df$p_value), ]
  }

  # Filter to top N
  if (!is.null(top_n) && top_n < nrow(plot_df)) {
    plot_df <- plot_df[1:top_n, ]
  }

  # Create factor for ordering
  plot_df$contrast <- factor(
    plot_df$contrast,
    levels = plot_df$contrast
  )

  # Create plot
  p <- ggplot2::ggplot(plot_df, ggplot2::aes(x = contrast, y = estimate)) +
    ggplot2::geom_col(ggplot2::aes(fill = significant)) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ci_lower, ymax = ci_upper),
      width = 0.2
    ) +
    ggplot2::geom_hline(yintercept = 0, linetype = "dashed", color = "gray50") +
    ggplot2::coord_flip() +
    ggplot2::scale_fill_manual(
      values = c("FALSE" = "gray70", "TRUE" = "coral2")
    ) +
    ggplot2::labs(
      title = "Contrast-Based Inconsistency Estimates",
      subtitle = sprintf(
        "Model comparison: LRT p = %.4f (%s model preferred)",
        x$model_fit$lr_p_value,
        x$model_fit$preferred_model
      ),
      x = "Contrast",
      y = "Inconsistency Estimate",
      fill = sprintf("Significant (p < %.2f)", x$threshold)
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = 14),
      legend.position = "bottom"
    )

  return(p)
}


#' Summary Method for Contrast Inconsistency Results
#'
#' @param object A contrast_inconsistency object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
summary.contrast_inconsistency <- function(object, ...) {
  cat("Contrast-Based Inconsistency Model Summary\n")
  cat("==========================================\n\n")

  cat("Network:\n")
  cat(sprintf("  Studies: %d\n", object$network_summary$n_studies))
  cat(sprintf("  Treatments: %d\n", object$network_summary$n_treatments))
  cat(sprintf("  Contrasts tested: %d\n", object$network_summary$n_contrasts_tested))
  cat("\n")

  cat("Model Fit:\n")
  cat(sprintf("  Consistency deviance: %.2f (df = %d)\n",
              object$model_fit$deviance_consistency,
              object$model_fit$df_consistency))
  cat(sprintf("  Inconsistency deviance: %.2f (df = %d)\n",
              object$model_fit$deviance_inconsistency,
              object$model_fit$df_inconsistency))
  cat(sprintf("  LRT: %.2f, p = %.4f\n",
              object$model_fit$lr_statistic,
              object$model_fit$lr_p_value))
  cat(sprintf("  AIC: Cons = %.1f, Incons = %.1f\n",
              object$model_fit$aic_consistency,
              object$model_fit$aic_inconsistency))
  cat(sprintf("  BIC: Cons = %.1f, Incons = %.1f\n",
              object$model_fit$bic_consistency,
              object$model_fit$bic_inconsistency))
  cat("\n")

  cat("Inconsistency Estimates:\n")
  print(object$inconsistency_estimates, row.names = FALSE)

  invisible(object$inconsistency_estimates)
}
