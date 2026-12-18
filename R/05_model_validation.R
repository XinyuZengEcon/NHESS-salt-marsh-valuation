####################################################
###               Model Validation              ###
####################################################
#out-of-sample R2, RMSE, MAE for the four specifications (Table 3)
#(a) 80/20 split, (b) 10-fold cross-validation
#input:  claim_subset/east_coast_claims_county.csv.gz
#output: output/Table3_fit_statistics.csv

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

packages <- c("dplyr","caret")
lapply(packages, require, character.only = TRUE)

east_coast_claims_county <- read.csv('claim_subset/east_coast_claims_county.csv.gz')

#variable rename
east_coast_claims_county <- east_coast_claims_county %>%
  rename(Water_depth = waterDepth,
         Floor = numberOfFloorsInTheInsuredBuilding,
         Basement_crawl   =Basement_Crawl )

#remove the missing data before fitting the model
clean_data <- east_coast_claims_county[complete.cases(east_coast_claims_county[, c("proportion", "Water_depth", "Floor", "Basement_crawl")]),]

# The four specifications, matching Table 3 columns (1)-(4)
formulas <- list(
  "(1) Water depth"  = proportion ~ Water_depth,
  "(2) + Floors"     = proportion ~ Water_depth + Floor,
  "(3) + Basement"   = proportion ~ Water_depth + Floor + Basement_crawl,
  "(4) Interactions" = proportion ~ Water_depth * Floor * Basement_crawl
)


##################################
# QAIC (Table 3)
##################################
#QAIC is suitable for quasi-likelihood models; dispersion parameter (phi) from model (1)
fits <- lapply(formulas, glm, data = clean_data, family = quasibinomial())
phi <- sum(residuals(fits[[1]], type = "deviance")^2) / df.residual(fits[[1]])

# Calculate QAIC manually
QAIC <- function(model, phi) {
  deviance(model) + 2 * (length(coef(model)) + 1) * phi
}
sapply(fits, QAIC, phi = phi)
#low QAIC means a better fit


##################################
# cross validation
##################################
#Cross-validation:Validation Set Approach(or data split)

# Set seed to generate a reproducible random sampling
set.seed(123)

# Creating training data as 80% of the dataset
random_sample <- createDataPartition(clean_data$proportion,
                                     p = 0.8, list = FALSE)

# Generating training dataset
training_dataset <- clean_data[random_sample, ]

# Generating testing dataset from rows not included in random_sample
testing_dataset <- clean_data[-random_sample, ]

# Function to calculate performance metrics
evaluate_model <- function(f, train_data, test_data) {
  model <- glm(f, data = train_data, family = quasibinomial())
  # Predicting on the test dataset
  predictions <- predict(model, test_data, type = "response")

  # Compute R², RMSE, and MAE
  data.frame(
    R2 = R2(predictions, test_data$proportion),
    RMSE = RMSE(predictions, test_data$proportion),
    MAE = MAE(predictions, test_data$proportion)
  )
}

holdout_tab <- do.call(rbind, lapply(formulas, evaluate_model, training_dataset, testing_dataset))
print(holdout_tab)


##################################
# 10-fold cross validation
##################################
# Define the control method for cross-validation
train_control <- trainControl(method = "cv", number = 10, # 10-fold CV
                              summaryFunction = defaultSummary, # Using the default summary function
                              classProbs = FALSE) # Not a classification problem

run_cv <- function(f) {
  set.seed(123)  # reset so all four use identical folds
  m <- train(f,
             data      = clean_data,
             method    = "glm",
             family    = quasibinomial(),
             trControl = train_control,
             metric    = "RMSE") # Using RMSE as a proxy for model performance
  m$results[, c("Rsquared", "RMSE", "MAE")]
}

cv_tab <- do.call(rbind, lapply(formulas, run_cv))
print(cv_tab)


#table for Table 3
fit_table <- data.frame(
  Specification = names(formulas),
  Holdout_R2    = round(holdout_tab$R2,   4),
  Holdout_RMSE  = round(holdout_tab$RMSE, 4),
  Holdout_MAE   = round(holdout_tab$MAE,  4),
  CV10_R2       = round(cv_tab$Rsquared,  4),
  CV10_RMSE     = round(cv_tab$RMSE,      4),
  CV10_MAE      = round(cv_tab$MAE,       4),
  row.names = NULL
)
print(fit_table, row.names = FALSE)

write.csv(fit_table, paste0(output_path, "Table3_fit_statistics.csv"), row.names = FALSE)


print("Table 3 QAIC and fit saved to output/Table3_fit_statistics.csv")
