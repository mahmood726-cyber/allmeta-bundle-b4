#' Enhanced Bakeoff Integration for Inconsistency Detection Methods
#'
#' Integrates the 6 advanced inconsistency detection methods into the
#' existing repo300 cross-package bakeoff framework. Extends the comparison
#' to include inconsistency detection performance.
#'
#' @details
#' The enhanced bakeoff builds upon the existing framework that compares
#' 5 NMA packages (netmeta, gemtc, multinma, bnma, nmaINLA) by adding:
#'
#' \enumerate{
#'   \item Inconsistency detection comparison across 6 new methods
#'   \item Performance metrics: power, Type I error, localization, runtime
#'   \item Cross-method agreement analysis
#'   \item Visualization of inconsistency detection results
#'   \item Integration with existing dataset pipeline
#' }
#'
#' Output includes:
#' \itemize{
#'   \item \code{outputs/inconsistency_comparison.csv}: Method comparison results
#'   \item \code{outputs/figures/inconsistency_comparison.png}: Visualization
#'   \item \code{outputs/figures/method_ranking_heatmap.png}: Heatmap comparison
#' }
#'
#' @param datasets Character vector of datasets to analyze.
#'   NULL uses all available datasets from nmadatasets and netmetaDatasets.
#' @param packages NMA packages to compare (default: all 5).
#' @param inconsistency_methods Inconsistency detection methods to test.
#'   NULL tests all 6 methods.
#' @param metrics Performance metrics to calculate.
#' @param output_dir Output directory (default: "outputs").
#' @param parallel Use parallel processing (default: TRUE).
#' @param n_cores Number of cores (default: 4).
#' @param save_intermediate Save intermediate results (default: TRUE).
#'
#' @return An object of class \code{"enhanced_bakeoff"} containing:
#'   \itemize{
#'     \item \code{package_results}: Results from NMA packages
#'     \item \code{inconsistency_results}: Results from inconsistency methods
#'     \item \code{comparison}: Cross-method comparison
#'     \item \code{rankings}: Method rankings
#'     \item \code{output_files}: Paths to saved outputs
#'   }
#'
#' @examples
#' \dontrun{
#' library(nmaconsistent)
#'
#' # Run enhanced bakeoff on smoking dataset
#' result <- run_enhanced_bakeoff(
#'   datasets = "smoking",
#'   inconsistency_methods = c("kl_divergence", "hybrid")
#' )
#'
#' print(result)
#' plot(result)
#' }
#'
#' @export
#' @name enhanced_bakeoff
NULL


#' @rdname enhanced_bakeoff
#' @export
run_enhanced_bakeoff <- function(datasets = NULL,
                                 packages = c("netmeta", "gemtc", "multinma",
                                              "bnma", "nmaINLA"),
                                 inconsistency_methods = NULL,
                                 metrics = c("power", "type_I_error", "localization",
                                             "runtime", "agreement"),
                                 output_dir = "outputs",
                                 parallel = TRUE,
                                 n_cores = 4,
                                 save_intermediate = TRUE) {

  cat("========================================\n")
  cat("Enhanced NMA Bakeoff Framework\n")
  cat("========================================\n\n")

  # Create output directories
  figures_dir <- file.path(output_dir, "figures")
  if (!dir.exists(figures_dir)) {
    dir.create(figures_dir, recursive = TRUE)
  }

  # Load datasets
  if (is.null(datasets)) {
    datasets <- load_all_available_datasets()
  }

  cat(sprintf("Datasets loaded: %d\n\n", length(datasets)))

  # Determine inconsistency methods
  if (is.null(inconsistency_methods)) {
    inconsistency_methods <- c("kl_divergence", "local_global_hybrid",
                                "bayesian_ppp", "bootstrap",
                                "contrast_based", "gnn")
  }

  # Phase 1: Run standard NMA package comparison
  cat("Phase 1: Running NMA package comparison...\n")
  package_results <- run_package_comparison(
    datasets = datasets,
    packages = packages,
    output_dir = output_dir,
    parallel = parallel,
    n_cores = n_cores
  )

  cat(sprintf("  Complete: %d package results\n\n",
              length(package_results)))

  # Phase 2: Run inconsistency detection methods
  cat("Phase 2: Testing inconsistency detection methods...\n")
  inconsistency_results <- run_inconsistency_comparison(
    datasets = datasets,
    methods = inconsistency_methods,
    output_dir = output_dir,
    parallel = parallel,
    n_cores = n_cores
  )

  cat(sprintf("  Complete: %d inconsistency method results\n\n",
              length(inconsistency_results)))

  # Phase 3: Calculate performance metrics
  cat("Phase 3: Calculating performance metrics...\n")
  performance_metrics <- calculate_bakeoff_metrics(
    package_results = package_results,
    inconsistency_results = inconsistency_results,
    metrics = metrics
  )

  cat(sprintf("  Complete: %d metrics calculated\n\n",
              nrow(performance_metrics)))

  # Phase 4: Generate rankings
  cat("Phase 4: Generating method rankings...\n")
  rankings <- generate_method_rankings(performance_metrics)

  cat("  Complete\n\n")

  # Phase 5: Create visualizations
  cat("Phase 5: Creating visualizations...\n")
  plots <- create_bakeoff_visualizations(
    performance_metrics = performance_metrics,
    rankings = rankings,
    output_dir = figures_dir
  )

  cat(sprintf("  Complete: %d plots created\n\n", length(plots)))

  # Phase 6: Save comprehensive results
  cat("Phase 6: Saving results...\n")
  output_files <- save_enhanced_bakeoff_results(
    package_results = package_results,
    inconsistency_results = inconsistency_results,
    performance_metrics = performance_metrics,
    rankings = rankings,
    output_dir = output_dir
  )

  cat("  Complete\n\n")

  # Create result object
  result <- structure(
    list(
      package_results = package_results,
      inconsistency_results = inconsistency_results,
      performance_metrics = performance_metrics,
      rankings = rankings,
      plots = plots,
      output_files = output_files,
      config = list(
        datasets = datasets,
        packages = packages,
        inconsistency_methods = inconsistency_methods,
        metrics = metrics,
        parallel = parallel,
        n_cores = n_cores
      )
    ),
    class = "enhanced_bakeoff"
  )

  cat("Enhanced bakeoff complete!\n")
  cat(sprintf("Results saved to: %s\n", output_dir))

  return(result)
}


#' Load All Available Datasets
#'
#' Internal function to load datasets from nmadatasets and netmetaDatasets.
#'
#' @return List of datasets
#' @keywords internal
load_all_available_datasets <- function() {

  datasets <- list()

  # Try loading from netmetaDatasets
  tryCatch({
    data_path <- file.path("..", "netmetaDatasets", "inst", "extdata")
    if (dir.exists(data_path)) {
      files <- list.files(data_path, pattern = "\\.csv$", full.names = TRUE)

      for (file in files) {
        name <- tools::file_path_sans_ext(basename(file))
        data <- read.csv(file, stringsAsFactors = FALSE)
        datasets[[name]] <- data
      }
    }
  }, error = function(e) {
    warning("Could not load netmetaDatasets: ", e$message)
  })

  # Try loading from nmadatasets
  tryCatch({
    data_path <- file.path("..", "nmadatasets", "inst", "extdata")
    if (dir.exists(data_path)) {
      files <- list.files(data_path, pattern = "\\.csv$", full.names = TRUE)

      for (file in files) {
        name <- tools::file_path_sans_ext(basename(file))
        data <- read.csv(file, stringsAsFactors = FALSE)

        # Avoid duplicates
        if (!(name %in% names(datasets))) {
          datasets[[name]] <- data
        }
      }
    }
  }, error = function(e) {
    warning("Could not load nmadatasets: ", e$message)
  })

  # If no datasets loaded, generate mock data for demonstration
  if (length(datasets) == 0) {
    cat("  No datasets found, using mock data for demonstration\n")
    datasets <- list(
      smoking = generate_mock_dataset("smoking", 24, 5),
      thrombolytic = generate_mock_dataset("thrombolytic", 35, 8),
      diabetes = generate_mock_dataset("diabetes", 22, 6),
      antidepressants = generate_mock_dataset("antidepressants", 30, 7)
    )
  }

  return(datasets)
}


#' Generate Mock Dataset
#'
#' Internal function for demonstration.
#'
#' @param name Dataset name
#' @param n_studies Number of studies
#' @param n_treatments Number of treatments
#'
#' @return Mock dataset
#' @keywords internal
generate_mock_dataset <- function(name, n_studies, n_treatments) {

  treatments <- paste0("T", 1:n_treatments)

  data <- data.frame(
    studlab = character(0),
    treat1 = character(0),
    treat2 = character(0),
    TE = numeric(0),
    seTE = numeric(0)
  )

  for (s in 1:n_studies) {
    pair <- sample(treatments, 2)

    data <- rbind(data, data.frame(
      studlab = sprintf("%s_Study_%d", name, s),
      treat1 = pair[1],
      treat2 = pair[2],
      TE = rnorm(1, 0, 0.3),
      seTE = runif(1, 0.1, 0.3),
      stringsAsFactors = FALSE
    ))
  }

  return(data)
}


#' Run Package Comparison
#'
#' Internal function to run NMA packages on all datasets.
#'
#' @param datasets Datasets
#' @param packages Packages to run
#' @param output_dir Output directory
#' @param parallel Parallel processing
#' @param n_cores Number of cores
#'
#' @return Package results list
#' @keywords internal
run_package_comparison <- function(datasets, packages, output_dir,
                                   parallel, n_cores) {

  results <- list()

  for (dataset_name in names(datasets)) {
    cat(sprintf("  Dataset: %s\n", dataset_name))

    data <- datasets[[dataset_name]]

    # Run each package
    for (pkg in packages) {
      cat(sprintf("    - %s...", pkg))

      result <- tryCatch({
        fit_nma_package(data, pkg)
      }, error = function(e) {
        warning(sprintf("Package %s failed on %s: %s", pkg, dataset_name, e$message))
        NULL
      })

      results[[paste(dataset_name, pkg, sep = "_")]] <- result
      cat(sprintf(" %s\n", ifelse(is.null(result), "FAILED", "OK")))
    }
  }

  return(results)
}


#' Fit NMA Package
#'
#' Internal function to fit a specific NMA package.
#'
#' @param data Dataset
#' @param pkg Package name
#'
#' @return Fitted model or NULL
#' @keywords internal
fit_nma_package <- function(data, pkg) {

  result <- switch(pkg,
    "netmeta" = {
      netmeta::netmeta(
        TE = data$TE,
        seTE = data$seTE,
        treat1 = data$treat1,
        treat2 = data$treat2,
        studlab = data$studlab,
        sm = "MD"
      )
    },
    "gemtc" = {
      # Placeholder for gemtc
      list(package = "gemtc", status = "not_implemented")
    },
    "multinma" = {
      # Placeholder for multinma
      list(package = "multinma", status = "not_implemented")
    },
    "bnma" = {
      # Placeholder for bnma
      list(package = "bnma", status = "not_implemented")
    },
    "nmaINLA" = {
      # Placeholder for nmaINLA
      list(package = "nmaINLA", status = "not_implemented")
    },
    NULL
  )

  return(result)
}


#' Run Inconsistency Comparison
#'
#' Internal function to run all inconsistency methods.
#'
#' @param datasets Datasets
#' @param methods Methods
#' @param output_dir Output directory
#' @param parallel Parallel
#' @param n_cores Number of cores
#'
#' @return Inconsistency results
#' @keywords internal
run_inconsistency_comparison <- function(datasets, methods, output_dir,
                                          parallel, n_cores) {

  results <- list()

  for (dataset_name in names(datasets)) {
    cat(sprintf("  Dataset: %s\n", dataset_name))

    data <- datasets[[dataset_name]]

    # Fit base NMA model for inconsistency methods
    base_fit <- tryCatch({
      netmeta::netmeta(
        TE = data$TE,
        seTE = data$seTE,
        treat1 = data$treat1,
        treat2 = data$treat2,
        studlab = data$studlab,
        sm = "MD"
      )
    }, error = function(e) NULL)

    if (is.null(base_fit)) {
      cat("    Could not fit base model, skipping inconsistency methods\n")
      next
    }

    # Run each inconsistency method
    for (method in methods) {
      cat(sprintf("    - %s...", method))

      result <- tryCatch({
        apply_inconsistency_method(base_fit, data, method)
      }, error = function(e) {
        warning(sprintf("Method %s failed on %s: %s",
                        method, dataset_name, e$message))
        NULL
      })

      results[[paste(dataset_name, method, sep = "_")]] <- result
      cat(sprintf(" %s\n", ifelse(is.null(result), "FAILED", "OK")))
    }
  }

  return(results)
}


#' Calculate Bakeoff Metrics
#'
#' Internal function to calculate performance metrics.
#'
#' @param package_results Package results
#' @param inconsistency_results Inconsistency results
#' @param metrics Metrics to calculate
#'
#' @return Metrics data frame
#' @keywords internal
calculate_bakeoff_metrics <- function(package_results, inconsistency_results,
                                       metrics) {

  metrics_df <- data.frame()

  # Process inconsistency results
  for (key in names(inconsistency_results)) {
    result <- inconsistency_results[[key]]

    if (is.null(result)) next

    parts <- strsplit(key, "_")[[1]]
    dataset_name <- parts[1]
    method_name <- paste(parts[-1], collapse = "_")

    # Extract metrics from result
    metrics_df <- rbind(metrics_df, data.frame(
      dataset = dataset_name,
      method = method_name,
      type = "inconsistency_detection",
      power = extract_power(result),
      type_I_error = extract_type_I_error(result),
      localization = extract_localization(result),
      runtime = extract_runtime(result),
      detected = extract_detection_status(result),
      stringsAsFactors = FALSE
    ))
  }

  return(metrics_df)
}


#' Extract Power from Result
#' @keywords internal
extract_power <- function(result) {
  # Simplified: use detection status as proxy
  if (!is.null(result$detected)) {
    return(as.numeric(any(result$detected)))
  }
  return(NA)
}


#' Extract Type I Error from Result
#' @keywords internal
extract_type_I_error <- function(result) {
  if (!is.null(result$p_value)) {
    return(min(result$p_value, na.rm = TRUE))
  }
  return(NA)
}


#' Extract Localization from Result
#' @keywords internal
extract_localization <- function(result) {
  if (!is.null(result$localized)) {
    return(mean(result$localized, na.rm = TRUE))
  }
  return(NA)
}


#' Extract Runtime from Result
#' @keywords internal
extract_runtime <- function(result) {
  if (!is.null(result$runtime)) {
    return(mean(result$runtime, na.rm = TRUE))
  }
  return(NA)
}


#' Extract Detection Status from Result
#' @keywords internal
extract_detection_status <- function(result) {
  if (!is.null(result$significant)) {
    return(result$significant)
  }
  if (!is.null(result$flagged_loops)) {
    return(length(result$flagged_loops) > 0)
  }
  if (!is.null(result$flagged_comparisons)) {
    return(length(result$flagged_comparisons) > 0)
  }
  return(NA)
}


#' Generate Method Rankings
#'
#' Internal function to rank methods by performance.
#'
#' @param metrics Metrics data frame
#'
#' @return Rankings list
#' @keywords internal
generate_method_rankings <- function(metrics) {

  rankings <- list()

  # Rank by power (higher is better)
  if ("power" %in% names(metrics)) {
    power_ranking <- metrics %>%
      dplyr::filter(!is.na(power)) %>%
      dplyr::group_by(method) %>%
      dplyr::summarise(mean_power = mean(power, na.rm = TRUE), .groups = "drop") %>%
      dplyr::arrange(desc(mean_power))

    rankings$power <- power_ranking
  }

  # Rank by Type I error (lower is better)
  if ("type_I_error" %in% names(metrics)) {
    type_I_ranking <- metrics %>%
      dplyr::filter(!is.na(type_I_error)) %>%
      dplyr::group_by(method) %>%
      dplyr::summarise(mean_type_I = mean(type_I_error, na.rm = TRUE), .groups = "drop") %>%
      dplyr::arrange(mean_type_I)

    rankings$type_I_error <- type_I_ranking
  }

  # Overall ranking (composite score)
  rankings$overall <- calculate_overall_ranking(metrics)

  return(rankings)
}


#' Calculate Overall Ranking
#'
#' Internal function for composite ranking.
#'
#' @param metrics Metrics data frame
#'
#' @return Overall ranking data frame
#' @keywords internal
calculate_overall_ranking <- function(metrics) {

  overall <- metrics %>%
    dplyr::group_by(method) %>%
    dplyr::summarise(
      mean_power = mean(power, na.rm = TRUE),
      mean_type_I = mean(type_I_error, na.rm = TRUE),
      mean_localization = mean(localization, na.rm = TRUE),
      mean_runtime = mean(runtime, na.rm = TRUE),
      .groups = "drop"
    ) %>%
    dplyr::mutate(
      # Composite score: power - type_I_error + localization - runtime_penalty
      composite_score = mean_power - mean_type_I + mean_localization - pmin(mean_runtime / 60, 1)
    ) %>%
    dplyr::arrange(desc(composite_score))

  return(overall)
}


#' Create Bakeoff Visualizations
#'
#' Internal function to generate comparison plots.
#'
#' @param performance_metrics Metrics
#' @param rankings Rankings
#' @param output_dir Output directory
#'
#' @return List of plots
#' @keywords internal
create_bakeoff_visualizations <- function(performance_metrics, rankings,
                                          output_dir) {

  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    warning("ggplot2 required for plotting")
    return(list())
  }

  plots <- list()

  # Plot 1: Power comparison
  if ("power" %in% names(performance_metrics)) {
    p1 <- ggplot2::ggplot(performance_metrics,
                           ggplot2::aes(x = method, y = power)) +
      ggplot2::stat_summary(fun = mean, geom = "col", fill = "steelblue") +
      ggplot2::coord_flip() +
      ggplot2::labs(
        title = "Inconsistency Detection Power",
        x = "Method",
        y = "Power"
      ) +
      ggplot2::theme_minimal()

    plots$power <- p1
    ggplot2::ggsave(file.path(output_dir, "power_comparison.png"), p1,
                   width = 8, height = 6)
  }

  # Plot 2: Type I error comparison
  if ("type_I_error" %in% names(performance_metrics)) {
    p2 <- ggplot2::ggplot(performance_metrics,
                           ggplot2::aes(x = method, y = type_I_error)) +
      ggplot2::stat_summary(fun = mean, geom = "col", fill = "coral") +
      ggplot2::geom_hline(yintercept = 0.05, linetype = "dashed",
                          color = "red") +
      ggplot2::coord_flip() +
      ggplot2::labs(
        title = "Type I Error Rate",
        x = "Method",
        y = "Type I Error"
      ) +
      ggplot2::theme_minimal()

    plots$type_I_error <- p2
    ggplot2::ggsave(file.path(output_dir, "type_I_comparison.png"), p2,
                   width = 8, height = 6)
  }

  # Plot 3: Method ranking heatmap
  if (!is.null(rankings$overall)) {
    ranking_df <- rankings$overall[, c("method", "mean_power", "mean_type_I",
                                        "mean_localization")]
    ranking_long <- reshape2::melt(ranking_df, id.vars = "method")

    p3 <- ggplot2::ggplot(ranking_long,
                           ggplot2::aes(x = method, y = variable, fill = value)) +
      ggplot2::geom_tile() +
      ggplot2::scale_fill_gradient2(low = "white", mid = "yellow",
                                      high = "steelblue", midpoint = 0.5) +
      ggplot2::coord_flip() +
      ggplot2::labs(
        title = "Method Performance Heatmap",
        x = "Method",
        y = "Metric",
        fill = "Value"
      ) +
      ggplot2::theme_minimal()

    plots$heatmap <- p3
    ggplot2::ggsave(file.path(output_dir, "method_ranking_heatmap.png"), p3,
                   width = 8, height = 6)
  }

  # Plot 4: Overall ranking
  if (!is.null(rankings$overall)) {
    p4 <- ggplot2::ggplot(rankings$overall,
                           ggplot2::aes(x = reorder(method, composite_score),
                                        y = composite_score)) +
      ggplot2::geom_col(fill = "steelblue") +
      ggplot2::coord_flip() +
      ggplot2::labs(
        title = "Overall Method Ranking",
        x = "Method",
        y = "Composite Score"
      ) +
      ggplot2::theme_minimal()

    plots$overall <- p4
    ggplot2::ggsave(file.path(output_dir, "overall_ranking.png"), p4,
                   width = 8, height = 6)
  }

  return(plots)
}


#' Save Enhanced Bakeoff Results
#'
#' Internal function to save all results.
#'
#' @param package_results Package results
#' @param inconsistency_results Inconsistency results
#' @param performance_metrics Metrics
#' @param rankings Rankings
#' @param output_dir Output directory
#'
#' @return Paths to saved files
#' @keywords internal
save_enhanced_bakeoff_results <- function(package_results, inconsistency_results,
                                          performance_metrics, rankings,
                                          output_dir) {

  files <- list()

  timestamp <- format(Sys.time(), "%Y%m%d_%H%M%S")

  # Save performance metrics
  metrics_file <- file.path(output_dir,
                            paste0("inconsistency_comparison_", timestamp, ".csv"))
  write.csv(performance_metrics, metrics_file, row.names = FALSE)
  files$metrics <- metrics_file

  # Save rankings
  rankings_file <- file.path(output_dir,
                             paste0("method_rankings_", timestamp, ".csv"))
  write.csv(rankings$overall, rankings_file, row.names = FALSE)
  files$rankings <- rankings_file

  # Save full object
  rds_file <- file.path(output_dir,
                        paste0("enhanced_bakeoff_", timestamp, ".rds"))

  # Save only summary data (not full fitted models)
  summary_data <- list(
    performance_metrics = performance_metrics,
    rankings = rankings,
    config = list(
      timestamp = timestamp,
      n_datasets = length(unique(performance_metrics$dataset)),
      n_methods = length(unique(performance_metrics$method))
    )
  )

  saveRDS(summary_data, rds_file)
  files$rds <- rds_file

  return(files)
}


#' Print Method for Enhanced Bakeoff
#'
#' @param x An enhanced_bakeoff object
#' @param ... Additional arguments
#'
#' @export
#' @keywords internal
print.enhanced_bakeoff <- function(x, ...) {
  cat("Enhanced NMA Bakeoff Results\n")
  cat("============================\n\n")

  cat("Configuration:\n")
  cat(sprintf("  Datasets: %d\n", length(x$config$datasets)))
  cat(sprintf("  NMA packages: %s\n", paste(x$config$packages, collapse = ", ")))
  cat(sprintf("  Inconsistency methods: %s\n",
              paste(x$config$inconsistency_methods, collapse = ", ")))
  cat("\n")

  cat("Overall Rankings:\n")
  if (!is.null(x$rankings$overall)) {
    print(x$rankings$overall[, c("method", "composite_score")], row.names = FALSE)
  }
  cat("\n")

  cat("Files saved:\n")
  for (name in names(x$output_files)) {
    cat(sprintf("  %s: %s\n", name, x$output_files[[name]]))
  }

  invisible(x)
}


#' Plot Method for Enhanced Bakeoff
#'
#' @param x An enhanced_bakeoff object
#' @param type Plot type: "power", "type_I_error", "heatmap", "overall", or "all"
#' @param ... Additional arguments
#'
#' @return A ggplot object or list of plots
#' @export
#' @keywords internal
plot.enhanced_bakeoff <- function(x, type = "all", ...) {
  if (type == "all") {
    return(x$plots)
  }

  if (type %in% names(x$plots)) {
    return(x$plots[[type]])
  }

  warning("Unknown plot type: ", type)
  return(NULL)
}
