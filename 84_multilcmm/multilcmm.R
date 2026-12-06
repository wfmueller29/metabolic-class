# Apply multilcmm to bw, gluc, and fat variables for age_wk + age_wk2
# covariates sex_M, strain_HET3
# subject id = idno

library(consoler)
library(lcmm)

load("../00a_clean_slam_c1-c10/output/main_all2.RDATA")
load("../00a_clean_slam_c1-c10/output/main_cat_surv.RDATA")

# ------------------------------------------------------------
# 1. Prepare data
# ------------------------------------------------------------

dat <- as.data.frame(main_all2)

# Confirm these labels match your data
table(dat$sex, useNA = "ifany")
table(dat$strain, useNA = "ifany")

dat$sex_M <- as.integer(dat$sex == "M")
dat$strain_HET3 <- as.integer(dat$strain == "HET3")

# Numeric subject identifier; preserve original idno
dat$id_num <- match(dat$idno, unique(dat$idno))

dat <- dat[order(dat$id_num, dat$age_wk), ]
rownames(dat) <- NULL

# ------------------------------------------------------------
# 2. Sample body weight at least 15 weeks apart within each mouse
#    Preserve glucose and fat measurements
# ------------------------------------------------------------

n_bw_before <- sum(!is.na(dat$bw))

keep_bw <- rep(FALSE, nrow(dat))

for (rows in split(seq_len(nrow(dat)), dat$id_num)) {
  last_age <- -Inf

  for (i in rows) {
    if (
      !is.na(dat$bw[i]) &&
        !is.na(dat$age_wk[i]) &&
        dat$age_wk[i] - last_age >= 15
    ) {
      keep_bw[i] <- TRUE
      last_age <- dat$age_wk[i]
    }
  }
}

dat$bw[!keep_bw] <- NA_real_

message(
  "Body-weight measurements retained: ",
  sum(!is.na(dat$bw)), " of ", n_bw_before
)

# Remove rows with no available outcome or missing model covariates
has_outcome <- rowSums(!is.na(dat[c("bw", "gluc", "fat")])) > 0

has_covariates <- complete.cases(
  dat[c("idno", "age_wk", "sex_M", "strain_HET3")]
)

dat <- dat[has_outcome & has_covariates, ]

# ------------------------------------------------------------
# 3. Center age, then square the centered age
# ------------------------------------------------------------

age_center <- mean(dat$age_wk)

dat$age_c <- dat$age_wk - age_center
dat$age_c2 <- dat$age_c^2

message("Age centered at ", round(age_center, 2), " weeks")

# ------------------------------------------------------------
# 4. Fit one-class starting model
#    random = ~ age_c includes a random intercept and linear slope
# ------------------------------------------------------------

models <- vector("list", 5)
names(models) <- paste0("G", 1:5)

models[[1]] <- multlcmm(
  fixed = bw + gluc + fat ~
    age_c + age_c2 + sex_M + strain_HET3,
  random = ~age_c,
  subject = "id_num",
  ng = 1,
  idiag = FALSE,
  link = c("linear", "linear", "linear"),
  data = dat,
  maxiter = 1000
)

if (models[[1]]$conv != 1) {
  stop("The one-class model did not converge. Resolve before continuing.")
}

# ------------------------------------------------------------
# 5. Fit 2–5 classes
#    Parallelize random starts across eight workers
# ------------------------------------------------------------

set.seed(123)

# ------------------------------------------------------------
# 5. Fit 2–5 classes using eight workers
# ------------------------------------------------------------

set.seed(123)

for (g in 2:5) {
  message("Fitting ", g, "-class model")

  fit <- tryCatch(
    eval(
      substitute(
        gridsearch(
          rep = 50,
          maxiter = 50,
          minit = models[[1]],
          cl = 8,
          multlcmm(
            fixed = bw + gluc + fat ~
              age_c + age_c2 + sex_M + strain_HET3,
            mixture = ~ age_c + age_c2,
            random = ~age_c,
            subject = "id_num",
            ng = CLASS_NUMBER,
            idiag = FALSE,
            link = c("linear", "linear", "linear"),
            data = dat,
            maxiter = 1000
          )
        ),
        list(CLASS_NUMBER = g)
      )
    ),
    error = function(e) {
      message(
        "Model with ", g, " classes failed: ",
        conditionMessage(e)
      )
      NULL
    }
  )

  models[g] <- list(fit)
}

# ------------------------------------------------------------
# 6. Compare models
# ------------------------------------------------------------

model_comparison <- do.call(
  rbind,
  lapply(seq_along(models), function(g) {
    m <- models[[g]]

    if (is.null(m)) {
      return(data.frame(
        Classes = g,
        Convergence = NA_integer_,
        LogLik = NA_real_,
        AIC = NA_real_,
        BIC = NA_real_,
        Smallest_class_pct = NA_real_
      ))
    }

    # All subjects belong to class 1 in the one-class model
    smallest_pct <- if (g == 1) {
      100
    } else {
      counts <- table(
        factor(m$pprob$class, levels = seq_len(g))
      )
      100 * min(counts) / sum(counts)
    }

    data.frame(
      Classes = g,
      Convergence = m$conv,
      LogLik = m$loglik,
      AIC = m$AIC,
      BIC = m$BIC,
      Smallest_class_pct = smallest_pct
    )
  })
)

print(model_comparison)

# ------------------------------------------------------------
# 7. Select lowest BIC among fully converged models
# ------------------------------------------------------------

eligible <- which(
  model_comparison$Convergence == 1 &
    is.finite(model_comparison$BIC)
)

if (length(eligible) == 0L) {
  stop("No converged model is available for selection.")
}

best_index <- eligible[
  which.min(model_comparison$BIC[eligible])
]

best_model <- models[[best_index]]

message("Selected model: ", best_model$ng, " class(es)")

summary(best_model)

if (best_model$ng > 1) {
  postprob(best_model)
}

# ------------------------------------------------------------
# 8. Extract class assignments with original mouse IDs
# ------------------------------------------------------------

id_lookup <- unique(dat[c("id_num", "idno")])

if (best_model$ng == 1) {
  class_assignments <- id_lookup
  class_assignments$class <- 1L
  class_assignments$prob1 <- 1
} else {
  class_assignments <- merge(
    id_lookup,
    best_model$pprob,
    by = "id_num",
    all.y = TRUE,
    sort = FALSE
  )
}

print(head(class_assignments))

print(table(class_assignments$class))

# ------------------------------------------------------------
# 9. Predict trajectories for a male HET3 mouse
#    Use the same age-centering value as in model fitting
# ------------------------------------------------------------

newdat <- data.frame(
  age_wk = seq(
    min(dat$age_wk),
    max(dat$age_wk),
    length.out = 200
  ),
  sex_M = 1L,
  strain_HET3 = 1L
)

newdat$age_c <- newdat$age_wk - age_center
newdat$age_c2 <- newdat$age_c^2

pred <- predictY(
  best_model,
  newdata = newdat,
  var.time = "age_wk",
  draws = FALSE
)

# ------------------------------------------------------------
# 10. Plot each outcome using consistent class colors
# ------------------------------------------------------------

class_colors <- c(
  "#0072B2", "#D55E00", "#009E73", "#CC79A7", "#E69F00"
)[seq_len(best_model$ng)]

plot_trajectories <- function() {
  old_par <- par(
    mfrow = c(1, 3),
    mar = c(4.5, 4.5, 3, 1),
    oma = c(0, 0, 2, 0)
  )
  on.exit(par(old_par))

  outcome_titles <- c("Body weight", "Glucose", "Fat mass")

  for (j in seq_along(outcome_titles)) {
    plot(
      pred,
      outcome = j,
      col = class_colors,
      lty = rep(1, best_model$ng),
      lwd = 2,
      xlab = "Age (weeks)",
      ylab = outcome_titles[j],
      main = outcome_titles[j],
      legend = paste("Class", seq_len(best_model$ng)),
      legend.loc = "topright",
      bty = "l"
    )
  }

  mtext(
    paste0(
      best_model$ng,
      "-class model: male HET3 predicted trajectories"
    ),
    outer = TRUE
  )
}

plot_trajectories()
