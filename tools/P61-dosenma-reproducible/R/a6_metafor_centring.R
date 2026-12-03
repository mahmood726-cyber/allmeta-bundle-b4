# Demonstration for PREREG A6: metafor's residual statistic for a design without a constant column
suppressMessages(library(metafor))
set.seed(1); k <- 12; X <- cbind(runif(k), runif(k)); y <- rnorm(k); v <- runif(k, .05, .2)
m <- rma(yi = y, vi = v, mods = X, intercept = FALSE, method = "FE"); f <- lm.wfit(X, y, 1 / v)
fc <- lm.wfit(X, y - mean(y), 1 / v)
cat("metafor QE:", m$QE, "\nweighted RSS (lm.wfit, uncentred y):", sum(f$residuals^2 / v),
    "\nweighted RSS with mean-centred y:", sum(fc$residuals^2 / v),
    "\nsame coefficients:", isTRUE(all.equal(unname(coef(m)), unname(f$coefficients))), "\nmetafor", as.character(packageVersion("metafor")), "\n")
