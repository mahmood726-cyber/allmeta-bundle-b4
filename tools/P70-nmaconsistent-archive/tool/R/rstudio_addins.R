# RStudio Addins for nmaconsistent
#
# This file configures RStudio addins for easy access to common functions.
#
# Note: These addins require the 'miniUI' and 'rstudioapi' packages.
# Install them with: install.packages(c("miniUI", "rstudioapi"))
# The addins will only be available if these packages are installed.

# =============================================================================
# ADDIN 1: Compare All Methods
# =============================================================================

#' RStudio Addin to Compare All Inconsistency Methods
#'
#' Interactive RStudio addin for comparing all inconsistency detection methods.
#' Requires miniUI, rstudioapi, bsplus, and shiny packages.
#'
#' @return Invisible NULL or the comparison result
#' @export
#' @rdname nmaconsistent_addins
#' @family rstudio_addins
compare_all_methods_addin <- function() {
  # Check for required packages
  if (!requireNamespace("miniUI", quietly = TRUE) ||
      !requireNamespace("rstudioapi", quietly = TRUE) ||
      !requireNamespace("bsplus", quietly = TRUE) ||
      !requireNamespace("shiny", quietly = TRUE)) {
    message("This addin requires miniUI, rstudioapi, bsplus, and shiny packages.")
    message("Install with: install.packages(c('miniUI', 'rstudioapi', 'bsplus', 'shiny'))")
    return(invisible(NULL))
  }

  # Try to get the network object from the current R session
  env <- rstudioapi::getActiveDocumentContext()

  # Try to find a netmeta object in the environment
  # This is a simplified version - in practice would parse the document

  ui <- miniUI::miniPage(
    miniUI::gadgetTitleBar("Compare All Inconsistency Methods"),
    miniUI::miniContentPanel(
      miniUI::fillRow(
        miniUI::fillCol(
          textInput("network_var",
                   "Network variable name:",
                   value = "fit",
                   placeholder = "e.g., fit"
          ),
          textInput("output_dir",
                   "Output directory:",
                   value = "outputs",
                   placeholder = "e.g., outputs"
          ),
          selectInput("methods",
                      "Methods to run:",
                      choices = c("All" = "all",
                                "KL Divergence" = "kl_divergence",
                                "Hybrid" = "hybrid",
                                "Bootstrap" = "bootstrap",
                                "Contrast-Based" = "contrast"),
                      selected = "all"
          ),
          miniUI::fillCol(
            bsplus::bsButton("run",
                             "Run Comparison",
                             icon = shiny::icon("play"),
                             style = "primary",
                             size = "large"),
            miniUI::fillCol(height = 10)  # Spacer
          )
        )
      )
    )
  )

  server <- function(input, output, session) {
    result_val <- reactiveVal(NULL)

    observeEvent(input$run, {
      # Validate inputs
      if (input$network_var == "") {
        showNotification("Please enter a network variable name",
                        type = "error", duration = 5)
        return()
      }

      # Try to get the network object
      network <- tryCatch({
        get(input$network_var, envir = .GlobalEnv)
      }, error = function(e) {
        showNotification(sprintf("Could not find '%s'", input$network_var),
                        type = "error", duration = 5)
        return(NULL)
      })

      if (is.null(network)) {
        return()
      }

      # Validate it's a netmeta object
      if (!inherits(network, "netmeta") && !inherits(network, "netmeta")) {
        showNotification(sprintf("'%s' is not a netmeta object", input$network_var),
                        type = "error", duration = 5)
        return()
      }

      # Run comparison
      withProgress(message = "Running comparison...", value = 0, {

        # Determine methods
        methods_to_use <- switch(input$methods,
          "all" = c("kl_divergence", "local_global_hybrid",
                   "bootstrap", "contrast_based"),
          "kl_divergence" = "kl_divergence",
          "hybrid" = "local_global_hybrid",
          "bootstrap" = "bootstrap",
          "contrast" = "contrast_based",
          "kl_divergence"  # default
        )

        # Run comparison
        result <- tryCatch({
          compare_all_methods(
            network,
            methods = methods_to_use,
            bootstrap_replications = 100  # Reduced for addin
          )
        }, error = function(e) {
          showNotification(sprintf("Error: %s", e$message),
                          type = "error", duration = 10)
          NULL
        })

        setProgress(1)
      })

      if (!is.null(result)) {
        result_val(result)

        # Display summary
        print_comparison_summary(result)

        # Save if output directory specified
        if (input$output_dir != "" && dir.exists(input$output_dir)) {
          export_comparison(result, output_dir = input$output_dir)
          showNotification(sprintf("Results saved to %s", input$output_dir),
                          type = "message", duration = 5)
        }

        showNotification("Comparison complete!", type = "message", duration = 3)
      }
    })

    observeEvent(result_val(), {
      if (!is.null(result_val())) {
        stopApp(result_val())
      }
    })

    # Handle stop button
    observeEvent(input$cancel, {
      stopApp(NULL)
    })
  }

  viewer <- dialogViewer("Compare All Methods", width = 400, height = 500)
  runGadget(ui, server, viewer)
}


# =============================================================================
# ADDIN 2: Get Method Recommendation
# =============================================================================

#' RStudio Addin to Get Method Recommendation
#'
#' Interactive RStudio addin for getting inconsistency method recommendations
#' based on network characteristics and analysis purpose.
#'
#' @return Invisible NULL or the recommendation result
#' @export
#' @rdname nmaconsistent_addins
#' @family rstudio_addins
recommend_method_addin <- function() {
  # Check for required packages
  if (!requireNamespace("miniUI", quietly = TRUE) ||
      !requireNamespace("rstudioapi", quietly = TRUE) ||
      !requireNamespace("shiny", quietly = TRUE)) {
    message("This addin requires miniUI, rstudioapi, and shiny packages.")
    message("Install with: install.packages(c('miniUI', 'rstudioapi', 'shiny'))")
    return(invisible(NULL))
  }

  ui <- miniUI::miniPage(
    miniUI::gadgetTitleBar("Get Method Recommendation"),
    miniUI::miniContentPanel(
      miniUI::fillCol(
        textInput("network_var",
                 "Network variable name:",
                 value = "fit",
                 placeholder = "e.g., fit"
        ),
        selectInput("purpose",
                    "Analysis purpose:",
                    choices = c("Exploratory Analysis" = "exploratory",
                              "Confirmatory Analysis" = "confirmatory",
                              "Validation/Sensitivity" = "validation"),
                    selected = "confirmatory"
        ),
        miniUI::fillCol(
          bsplus::bsButton("run",
                           "Get Recommendation",
                           icon = shiny::icon("question"),
                           style = "primary",
                           size = "large")
        )
      )
    )
  )

  server <- function(input, output, session) {
    result_val <- reactiveVal(NULL)

    observeEvent(input$run, {
      # Get network object
      network <- tryCatch({
        get(input$network_var, envir = .GlobalEnv)
      }, error = function(e) {
        showNotification(sprintf("Could not find '%s'", input$network_var),
                        type = "error", duration = 5)
        return(NULL)
      })

      if (is.null(network)) {
        return()
      }

      # Validate
      if (!inherits(network, "netmeta") && !inherits(network, "netmeta")) {
        showNotification("Object is not a netmeta object",
                        type = "error", duration = 5)
        return()
      }

      # Get recommendation
      recommendation <- recommend_method(network, purpose = input$purpose)

      # Display recommendation
      cat("\n=== METHOD RECOMMENDATION ===\n")
      cat(sprintf("Purpose: %s\n", input$purpose))
      cat(sprintf("Recommended: %s\n", recommendation$primary))
      cat(sprintf("Rationale: %s\n", recommendation$rationale))
      cat(sprintf("Alternatives: %s\n",
                  paste(recommendation$alternatives, collapse = ", ")))

      result_val(recommendation)

      showNotification("Recommendation complete! See Console for details",
                      type = "message", duration = 5)

      # Also show in dialog
      showModal(
        modalDialog(
          title = "Recommendation",
          sprintf("Recommended Method: **%s**", recommendation$primary),
          tags$div(
            tags$strong("Rationale: "),
            recommendation$rationale,
            tags$br(), tags$br(),
            tags$strong("Alternatives: "),
            paste(recommendation$alternatives, collapse = ", ")
          ),
          easyClose = TRUE,
          footer = NULL
        )
      )

      stopApp(recommendation)
    })

    observeEvent(result_val(), {
      if (!is.null(result_val())) {
        stopApp(result_val())
      }
    })
  }

  viewer <- dialogViewer("Get Method Recommendation", width = 400, height = 400)
  runGadget(ui, server, viewer)
}


# =============================================================================
# ADDIN 3: Generate Inconsistency Report
# =============================================================================

#' RStudio Addin to Generate Inconsistency Report
#'
#' Interactive RStudio addin for generating formatted inconsistency reports.
#' Requires miniUI, rstudioapi, and shiny packages.
#'
#' @return Invisible NULL or the report file path
#' @export
#' @rdname nmaconsistent_addins
#' @family rstudio_addins
generate_report_addin <- function() {
  # Check for required packages
  if (!requireNamespace("miniUI", quietly = TRUE) ||
      !requireNamespace("rstudioapi", quietly = TRUE) ||
      !requireNamespace("shiny", quietly = TRUE)) {
    message("This addin requires miniUI, rstudioapi, and shiny packages.")
    message("Install with: install.packages(c('miniUI', 'rstudioapi', 'shiny'))")
    return(invisible(NULL))
  }

  ui <- miniUI::miniPage(
    miniUI::gadgetTitleBar("Generate Inconsistency Report"),
    miniUI::miniContentPanel(
      miniUI::fillCol(
        textInput("result_var",
                 "Result object name:",
                 value = "result",
                 placeholder = "e.g., result or comparison"
        ),
        selectInput("format",
                    "Output format:",
                    choices = c("HTML" = "html",
                              "PDF" = "pdf",
                              "Word" = "word",
                              "Text" = "txt"),
                    selected = "html"
        ),
        textInput("output_file",
                 "Output file (without extension):",
                 value = "inconsistency_report",
                 placeholder = "e.g., inconsistency_report"
        ),
        checkboxInput("include_plots",
                       "Include plots",
                       value = TRUE),
        miniUI::fillCol(
          bsplus::bsButton("run",
                           "Generate Report",
                           icon = shiny::icon("doc"),
                           style = "primary",
                           size = "large")
        )
      )
    )
  )

  server <- function(input, output, session) {
    result_val <- reactiveVal(NULL)

    observeEvent(input$run, {
      # Get result object
      result_obj <- tryCatch({
        get(input$result_var, envir = .GlobalEnv)
      }, error = function(e) {
        showNotification(sprintf("Could not find '%s'", input$result_var),
                        type = "error", duration = 5)
        return(NULL)
      })

      if (is.null(result_obj)) {
        return()
      }

      # Generate report
      output_file <- sprintf("%s.%s", input$output_file, input$format)

      withProgress(message = "Generating report...", value = 0, {

        # Determine result type
        if (inherits(result_obj, "data.frame")) {
          # It's a comparison summary
          # Create simple report
          lines <- c(
            "INCONSISTENCY ANALYSIS REPORT",
            paste("Generated:", Sys.Date()),
            "",
            "METHOD COMPARISON SUMMARY",
            "=========================",
            ""
          )

          for (i in 1:nrow(result_obj)) {
            lines <- c(lines,
              sprintf("%s:", result_obj$method[i]),
              sprintf("  Detected: %s", result_obj$detected[i]),
              sprintf("  P-value: %s", result_obj$p_value[i])
            )
          }

          writeLines(lines, output_file)

        } else if (is.list(result_obj) && !is.null(result_obj$summary)) {
          # It's a comparison result from compare_all_methods
          writeLines(c(
            "INCONSISTENCY ANALYSIS REPORT",
            paste("Generated:", Sys.Date()),
            "",
            capture.output(print_comparison_summary(result_obj))
          ), output_file)

        } else {
          # Single result object
          lines <- c(
            "INCONSISTENCY ANALYSIS REPORT",
            paste("Generated:", Sys.Date()),
            "",
            capture.output(print(result_obj))
          )
          writeLines(lines, output_file)
        }

        setProgress(1)
      })

      result_val(output_file)

      showNotification(sprintf("Report saved to %s", output_file),
                      type = "message", duration = 5)

      stopApp(output_file)
    })

    observeEvent(result_val(), {
      if (!is.null(result_val())) {
        stopApp(result_val())
      }
    })
  }

  viewer <- dialogViewer("Generate Report", width = 400, height = 400)
  runGadget(ui, server, viewer)
}


# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

#' Helper to create a dialog viewer
#' @keywords internal
dialogViewer <- function(title, width = 400, height = 400) {
  rstudioapi::dialogViewer(title, width = width, height = height)
}
