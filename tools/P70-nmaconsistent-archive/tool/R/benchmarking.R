#' Benchmarking and Performance Utilities
#'
#' Tools for benchmarking inconsistency detection methods

#' Benchmark All Methods
#'
#' Benchmarks all inconsistency detection methods on a given network
#' to compare runtime and memory usage.
#'
#' @param network A netmeta object
#' @param n_reps Number of replications (default: 10)
#' @param methods Methods to benchmark
#' @param warmup Number of warmup runs (default: 2)
#'
#' @return Data frame with benchmarking results
#' @export
#' @examples
#' \dontrun{
#' benchmark_results <- benchmark_methods(network, n_reps = 5)
#' print(benchmark_results)
#'
#' # Plot results
#' library(ggplot2)
#' ggplot(benchmark_results, aes(x = method, y = runtime)) +
#'   geom_boxplot()
#' }
benchmark_methods <- function(network,
                               n_reps = 10,
                               methods = c("kl_divergence", "local_global_hybrid",
                                          "contrast_based"),
                               warmup = 2) {

  cat(sprintf("Benchmarking %d methods with %d replications...\n",
              length(methods), n_reps))
  cat("================================================\n\n")

  results <- list()

  for (method in methods) {
    cat(sprintf("Benchmarking %s...\n", pretty_method_name(method)))

    # Warmup runs
    cat("  Warmup...")
    for (i in seq_len(warmup)) {
      tryCatch({
        run_single_method(network, method, bootstrap_B = 50)
      }, error = function(e) NULL)
    }
    cat(" Done.\n")

    # Timed runs
    cat("  Running benchmarks...")
    runtimes <- numeric(n_reps)
    memory <- numeric(n_reps)

    for (i in seq_len(n_reps)) {
      gc()  # Force garbage collection

      mem_before <- pryr::mem_used()$reset

      start_time <- Sys.time()
      result <- tryCatch({
        run_single_method(network, method, bootstrap_B = 100)
      }, error = function(e) NULL)
      end_time <- Sys.time()

      runtimes[i] <- as.numeric(difftime(end_time, start_time, units = "secs"))

      mem_after <- pryr::mem_used()$reset
      memory[i] <- mem_after - mem_before
    }
    cat(" Done.\n")

    # Store results
    results[[method]] <- data.frame(
      method = pretty_method_name(method),
      runtime = runtimes,
      memory_mb = memory / 1024^2,  # Convert to MB
      rep = 1:n_reps,
      stringsAsFactors = FALSE
    )

    cat(sprintf("  Mean runtime: %.3f s (SD: %.3f)\n",
                mean(runtimes), sd(runtimes)))
    cat(sprintf("  Mean memory: %.2f MB\n\n", mean(memory) / 1024^2))
  }

  # Combine results
  combined <- do.call(rbind, results)
  rownames(combined) <- NULL

  # Add summary statistics
  summary_stats <- combined %>%
    dplyr::group_by(method) %>%
    dplyr::summarise(
      mean_runtime = mean(runtime),
      sd_runtime = sd(runtime),
      min_runtime = min(runtime),
      max_runtime = max(runtime),
      mean_memory = mean(memory_mb),
      .groups = "drop"
    )

  cat("Benchmark Summary:\n")
  cat("=================\n")
  print(summary_stats)

  attr(combined, "summary") <- summary_stats

  return(combined)
}


#' Run Single Method
#'
#' Internal function to run a single method for benchmarking.
#'
#' @param network Network object
#' @param method Method name
#' @param bootstrap_B Bootstrap iterations (if applicable)
#' @return Method result
#' @keywords internal
run_single_method <- function(network, method, bootstrap_B = 100) {

  switch(method,
    "kl_divergence" = kl_inconsistency(network),
    "local_global_hybrid" = local_global_hybrid(network),
    "bootstrap" = bootstrap_inconsistency(network, B = bootstrap_B),
    "contrast_based" = contrast_inconsistency(network),
    NULL
  )
}


#' Profile Method
#'
#' Profiles a single method to identify performance bottlenecks.
#'
#' @param network A netmeta object
#' @param method Method to profile
#' @param profile_memory Also profile memory (default: FALSE)
#'
#' @return profvis object or list with profiling results
#' @export
#' @examples
#' \dontrun{
#' # Requires profvis package
#' profile_result <- profile_method(network, "kl_divergence")
#' profile_result
#' }
profile_method <- function(network, method, profile_memory = FALSE) {

  if (!requireNamespace("profvis", quietly = TRUE)) {
    stop("Package 'profvis' is required for profiling")
  }

  cat(sprintf("Profiling %s...\n", pretty_method_name(method)))

  profiling_code <- switch(method,
    "kl_divergence" = quote(kl_inconsistency(network)),
    "local_global_hybrid" = quote(local_global_hybrid(network)),
    "bootstrap" = quote(bootstrap_inconsistency(network, B = 100)),
    "contrast_based" = quote(contrast_inconsistency(network)),
    stop(paste("Unknown method:", method))
  )

  profvis::profvis({
    result <- eval(profiling_code)
  }, memory = profile_memory)
}


#' Stress Test Method
#'
#' Tests method performance on increasingly large networks.
#'
#' @param base_network Base network to scale up
#' @param method Method to test
#' @param scales Vector of scale factors (default: c(1, 2, 5, 10))
#' @param n_reps Replications per scale (default: 3)
#'
#' @return Data frame with scaling results
#' @export
#' @examples
#' \dontrun{
#' stress_results <- stress_test_method(network, "kl_divergence")
#' plot(stress_results$scale, stress_results$runtime, type = "b")
#' }
stress_test_method <- function(base_network, method,
                                 scales = c(1, 2, 5, 10),
                                 n_reps = 3) {

  cat(sprintf("Stress testing %s...\n", pretty_method_name(method)))
  cat("==================================\n\n")

  results <- list()

  for (scale in scales) {
    cat(sprintf("Scale factor: %dx\n", scale))

    # Create scaled network (duplicate studies)
    scaled_network <- scale_network(base_network, scale)

    runtimes <- numeric(n_reps)

    for (rep in seq_len(n_reps)) {
      start_time <- Sys.time()
      result <- tryCatch({
        run_single_method(scaled_network, method, bootstrap_B = 50)
      }, error = function(e) NULL)
      end_time <- Sys.time()

      runtimes[rep] <- as.numeric(difftime(end_time, start_time, units = "secs"))
    }

    results[[as.character(scale)]] <- data.frame(
      scale = scale,
      n_studies = length(unique(scaled_network$studlab)),
      n_comparisons = nrow(scaled_network$studies),
      runtime = runtimes,
      rep = 1:n_reps,
      stringsAsFactors = FALSE
    )

    cat(sprintf("  Mean runtime: %.3f s\n\n", mean(runtimes)))
  }

  combined <- do.call(rbind, results)
  rownames(combined) <- NULL

  cat("Stress Test Summary:\n")
  cat("====================\n")

  summary_stats <- combined %>%
    dplyr::group_by(scale, n_studies, n_comparisons) %>%
    dplyr::summarise(
      mean_runtime = mean(runtime),
      sd_runtime = sd(runtime),
      .groups = "drop"
    )

  print(summary_stats)

  attr(combined, "summary") <- summary_stats

  return(combined)
}


#' Scale Network for Stress Testing
#'
#' Creates a larger network by duplicating studies.
#'
#' @param network Original network
#' @param scale Scale factor
#' @return Scaled network
#' @keywords internal
scale_network <- function(network, scale) {

  if (scale == 1) return(network)

  # Duplicate study data
  original_data <- data.frame(
    studlab = network$studlab,
    treat1 = network$treat1,
    treat2 = network$treat2,
    TE = network$TE,
    seTE = network$seTE
  )

  scaled_data <- do.call(rbind, lapply(1:scale, function(i) {
    data <- original_data
    data$studlab <- paste0(data$studlab, "_copy", i)
    data
  }))

  # Refit netmeta
  scaled_network <- netmeta::netmeta(
    TE = scaled_data$TE,
    seTE = scaled_data$seTE,
    treat1 = scaled_data$treat1,
    treat2 = scaled_data$treat2,
    studlab = scaled_data$studlab,
    sm = network$sm,
    comb.fixed = network$comb.fixed,
    comb.random = network$comb.random
  )

  return(scaled_network)
}


#' Compare Scalability
#'
#' Compares scalability of multiple methods.
#'
#' @param base_network Base network
#' @param methods Methods to compare
#' @param scales Scale factors to test
#' @param n_reps Replications per scale (default: 3)
#'
#' @return Data frame with scalability comparison
#' @export
#' @examples
#' \dontrun{
#' scalability <- compare_scalability(network,
#'   methods = c("kl_divergence", "hybrid", "contrast"),
#'   scales = c(1, 2, 5)
#' )
#'
#' library(ggplot2)
#' ggplot(scalability, aes(x = n_studies, y = runtime, color = method)) +
#'   geom_line() + geom_point() +
#'   scale_x_log10() + scale_y_log10()
#' }
compare_scalability <- function(base_network,
                                 methods = c("kl_divergence", "local_global_hybrid",
                                            "contrast_based"),
                                 scales = c(1, 2, 5, 10),
                                 n_reps = 3) {

  cat("Comparing method scalability...\n")
  cat("==============================\n\n")

  results <- list()

  for (method in methods) {
    cat(sprintf("Testing %s...\n", pretty_method_name(method)))

    method_results <- stress_test_method(
      base_network,
      method,
      scales = scales,
      n_reps = n_reps
    )

    method_results$method <- pretty_method_name(method)
    results[[method]] <- method_results
  }

  combined <- do.call(rbind, results)
  rownames(combined) <- NULL

  # Create summary for plotting
  summary_stats <- combined %>%
    dplyr::group_by(method, scale, n_studies) %>%
    dplyr::summarise(
      mean_runtime = mean(runtime),
      se_runtime = sd(runtime) / sqrt(n()),
      .groups = "drop"
    )

  cat("\nScalability Summary:\n")
  cat("====================\n")
  print(summary_stats)

  attr(combined, "summary") <- summary_stats

  return(combined)
}


#' Performance Report
#'
#' Generates a comprehensive performance report for all methods.
#'
#' @param network Test network
#' @param output_dir Output directory for report
#' @param run_stress_test Include stress testing (default: FALSE)
#'
#' @return List with all benchmarking results
#' @export
#' @examples
#' \dontrun{
#' report <- performance_report(network, run_stress_test = TRUE)
#' }
performance_report <- function(network,
                                output_dir = "outputs",
                                run_stress_test = FALSE) {

  cat("Generating Performance Report\n")
  cat("=============================\n\n")

  # Create output directory
  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }

  results <- list()

  # 1. Basic benchmarking
  cat("1. Basic Benchmarking...\n")
  results$benchmark <- benchmark_methods(network, n_reps = 5)

  # 2. Stress testing (optional)
  if (run_stress_test) {
    cat("\n2. Stress Testing...\n")
    results$stress_test <- compare_scalability(
      network,
      scales = c(1, 2, 5),
      n_reps = 3
    )
  }

  # 3. Memory profiling (if profvis available)
  if (requireNamespace("pryr", quietly = TRUE)) {
    cat("\n3. Memory Usage...\n")

    memory_results <- list()
    for (method in c("kl_divergence", "local_global_hybrid", "contrast_based")) {
      cat(sprintf("  Testing %s...\n", pretty_method_name(method)))

      mem_before <- pryr::mem_used()$reset
      result <- tryCatch({
        run_single_method(network, method)
      }, error = function(e) NULL)
      mem_after <- pryr::mem_used()$reset

      memory_results[[method]] <- data.frame(
        method = pretty_method_name(method),
        memory_mb = (mem_after - mem_before) / 1024^2,
        stringsAsFactors = FALSE
      )
    }

    results$memory <- do.call(rbind, memory_results)
    print(results$memory)
  }

  # 4. Generate report
  cat("\n4. Generating Report...\n")

  # Save results
  write.csv(results$benchmark,
            file.path(output_dir, "benchmark_results.csv"),
            row.names = FALSE)

  if (run_stress_test) {
    write.csv(attr(results$stress_test, "summary"),
              file.path(output_dir, "scalability_summary.csv"),
              row.names = FALSE)
  }

  if (!is.null(results$memory)) {
    write.csv(results$memory,
              file.path(output_dir, "memory_usage.csv"),
              row.names = FALSE)
  }

  # Create text report
  report_lines <- character(0)
  report_lines <- c(report_lines, "INCONSISTENCY DETECTION PERFORMANCE REPORT")
  report_lines <- c(report_lines, paste("Generated:", Sys.time()))
  report_lines <- c(report_lines, "")

  # Benchmark summary
  bench_summary <- attr(results$benchmark, "summary")
  report_lines <- c(report_lines, "1. RUNTIME PERFORMANCE")
  report_lines <- c(report_lines, "---------------------")
  for (i in 1:nrow(bench_summary)) {
    report_lines <- c(report_lines, sprintf(
      "%s: %.3f \\u00b1 %.3f s",
      bench_summary$method[i],
      bench_summary$mean_runtime[i],
      bench_summary$sd_runtime[i]
    ))
  }
  report_lines <- c(report_lines, "")

  # Scalability summary (if available)
  if (run_stress_test) {
    scale_summary <- attr(results$stress_test, "summary")
    report_lines <- c(report_lines, "2. SCALABILITY")
    report_lines <- c(report_lines, "-------------")
    # Add key findings
    report_lines <- c(report_lines, "")
  }

  # Memory summary (if available)
  if (!is.null(results$memory)) {
    report_lines <- c(report_lines, "3. MEMORY USAGE")
    report_lines <- c(report_lines, "-------------")
    for (i in 1:nrow(results$memory)) {
      report_lines <- c(report_lines, sprintf(
        "%s: %.2f MB",
        results$memory$method[i],
        results$memory$memory_mb[i]
      ))
    }
  }

  # Write report
  report_file <- file.path(output_dir, "performance_report.txt")
  writeLines(report_lines, report_file)

  cat(sprintf("\nReport saved to: %s\n", report_file))

  return(results)
}


#' Plot Benchmark Results
#'
#' Creates visualization of benchmark results.
#'
#' @param benchmark_results Output from benchmark_methods()
#'
#' @return ggplot2 object
#' @export
#' @examples
#' \dontrun{
#' bench <- benchmark_methods(network)
#' plot_benchmark_results(bench)
#' }
plot_benchmark_results <- function(benchmark_results) {

  summary_data <- attr(benchmark_results, "summary")

  p <- ggplot2::ggplot(summary_data,
                       ggplot2::aes(x = reorder(method, -mean_runtime),
                                    y = mean_runtime)) +
    ggplot2::geom_col(fill = "#4DAF4A", alpha = 0.8) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = mean_runtime - sd_runtime,
                   ymax = mean_runtime + sd_runtime),
      width = 0.2
    ) +
    ggplot2::geom_text(
      ggplot2::aes(label = sprintf("%.3f s", mean_runtime)),
      hjust = -0.2,
      size = 3.5
    ) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "Method Runtime Comparison",
      subtitle = "Mean \\u00b1 SD (n replications)",
      x = "Method",
      y = "Runtime (seconds)"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold"),
      axis.text.y = ggplot2::element_text(size = 10)
    )

  return(p)
}


#' Plot Scalability Results
#'
#' Creates visualization of scalability testing results.
#'
#' @param scalability_results Output from compare_scalability()
#'
#' @return ggplot2 object
#' @export
#' @examples
#' \dontrun{
#' scale_results <- compare_scalability(network)
#' plot_scalability_results(scale_results)
#' }
plot_scalability_results <- function(scalability_results) {

  summary_data <- attr(scalability_results, "summary")

  p <- ggplot2::ggplot(summary_data,
                       ggplot2::aes(x = n_studies, y = mean_runtime,
                                    color = method, group = method)) +
    ggplot2::geom_line(size = 1) +
    ggplot2::geom_point(size = 3) +
    ggplot2::geom_ribbon(
      ggplot2::aes(ymin = mean_runtime - se_runtime,
                   ymax = mean_runtime + se_runtime,
                   fill = method),
      alpha = 0.2
    ) +
    ggplot2::scale_x_log10() +
    ggplot2::scale_y_log10() +
    ggplot2::labs(
      title = "Method Scalability Comparison",
      subtitle = "Runtime vs network size",
      x = "Number of studies",
      y = "Mean runtime (seconds)",
      color = "Method",
      fill = "Method"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold"),
      legend.position = "bottom"
    )

  return(p)
}
