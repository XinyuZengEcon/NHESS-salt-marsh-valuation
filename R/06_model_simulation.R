####################################################
###               Simulation Result              ###
####################################################
#marsh benefit = damage without marsh - damage with marsh, NFIP-derived function
#storm 0157 (Table 4) and storm 1313 (Table A2)
#input:  claim_subset/east_coast_claims_county.csv.gz
#        Chatham_county/Chatham.xlsx (parcel value, NSI structure, simulated depth at each house)
#        usace_result/Chatham_usace_damage.csv (USACE column of Table 4 and Table A2)
#output: simulation/Chatham_east_map.xlsx (used by the tables, figures and maps)
#        output/Table4_TableA2_benefits.csv

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")
dir.create("simulation", showWarnings = FALSE)

packages <- c("dplyr", "readxl", "ggplot2", "stargazer", "psych", "writexl", "margins")
lapply(packages, require, character.only = TRUE)

##############################
# Flood-depth model
##############################

east_coast_claims_county <- read.csv('claim_subset/east_coast_claims_county.csv.gz')
#get the data for prediction
east_coast_claims_county <- east_coast_claims_county %>%
  rename(Water_depth = waterDepth,
        Floor = numberOfFloorsInTheInsuredBuilding,
        Basement_crawl   =Basement_Crawl )

#estimation sample: all claims with proportion in [0,1], same sample as Table 3 (N = 232,790)
#note: fitting on proportion > 0 only gives 30,208 and 33,092 instead of 30,227 and 33,115 (Table 4)
east_coast_claims_county2 <- east_coast_claims_county


# Fitting logistic regression models (water depth in feet)
model_frac_logit_all1 <- glm(proportion ~ Water_depth,
                             data = east_coast_claims_county2,
                             family = quasibinomial())

model_frac_logit_all15 <- glm(proportion ~ Water_depth + Floor ,
                              data = east_coast_claims_county2,
                              family = quasibinomial())

model_frac_logit_all2 <- glm(proportion ~ Water_depth + Floor +Basement_crawl,
                             data = east_coast_claims_county2,
                             family = quasibinomial())

model_frac_logit_all3 <- glm(proportion ~ Water_depth * Floor * Basement_crawl,
                             data = east_coast_claims_county2,
                             family = quasibinomial())

#models in a list: a long stargazer() call gives "the condition has length > 1" in R >= 4.2
model_list <- list(model_frac_logit_all1, model_frac_logit_all15, model_frac_logit_all2, model_frac_logit_all3)
stargazer(model_list, title = "Fractional logistic regression results:east coast county", type = "text")

#marginal effects
mg1<-margins(model_frac_logit_all1)
mg2<-margins(model_frac_logit_all2)
mg3<-margins(model_frac_logit_all3)

summary(mg1)
summary(mg2)
summary(mg3)

#make summary
d <- east_coast_claims_county[, c("proportion","Water_depth", "Floor", "Basement_crawl")]
describe(d, fast = TRUE)


##############################
# prepare for the chatham data
##############################
#read the dataset
d <- read_excel( "Chatham_county/Chatham.xlsx")

#get the sing family house
Single_house <- d %>%
  filter(occtype %in% c("RES1-1SNB", "RES1-1SWB", "RES1-2SNB", "RES1-2SWB", "RES1-3SNB", "RES1-3SWB"))%>%
  mutate(story = case_when(
    occtype %in% c("RES1-1SNB", "RES1-1SWB") ~ 1,
    occtype %in% c("RES1-2SNB", "RES1-2SWB") ~ 2,
    occtype %in% c("RES1-3SNB", "RES1-3SWB") ~ 3,
    TRUE ~ NA  # Assign NA for other values
  ))%>%
  mutate(basement = case_when(
    occtype %in% c("RES1-1SNB", "RES1-2SNB", "RES1-3SNB") ~ 0,
    occtype %in% c("RES1-1SWB", "RES1-2SWB", "RES1-3SWB") ~ 1,
    TRUE ~ NA  # Assign NA for other values
  ))


# convert storm water depth meter to feet
Single_house$depth_Storm_0157_f <- Single_house$maxele_depth_Storm_0157 * 3.28084
Single_house$depth_Storm_1313_f <- Single_house$maxele_depth_Storm_1313 * 3.28084
Single_house$depth_Storm_noMarsh_0157_f  <- Single_house$maxele_depth_Storm_noMarsh_0157 * 3.28084
Single_house$depth_Storm_noMarsh_1313_f  <- Single_house$maxele_depth_Storm_noMarsh_1313 * 3.28084

#matt: use the storm innudation depth- height above ground; get the actual height
Single_house$depth_Storm_0157_f2 <- Single_house$depth_Storm_0157_f - Single_house$found_ht
Single_house$depth_Storm_1313_f2 <- Single_house$depth_Storm_1313_f - Single_house$found_ht
Single_house$depth_Storm_noMarsh_0157_f2  <- Single_house$depth_Storm_noMarsh_0157_f - Single_house$found_ht
Single_house$depth_Storm_noMarsh_1313_f2  <- Single_house$depth_Storm_noMarsh_1313_f - Single_house$found_ht


#drop found_ht >8
hist(Single_house$found_ht)

#quantile of real estate
quantile(Single_house$REAL_ESTAT, prob = seq(0,1, 0.01))
#restricted the sample to observations with real estate values between 1 percentile and 98 percentile
#consistent with the USACE calculation

# Calculate the percentiles
percentile_1 <- quantile(Single_house$REAL_ESTAT, probs = 0.01) #21,100
percentile_98 <- quantile(Single_house$REAL_ESTAT, probs = 0.98) #1,182,138

# Filter the dataset drop found_ht >8 and quantile cutoff
dat <- Single_house %>%
  filter(found_ht <= 8, REAL_ESTAT >= percentile_1, REAL_ESTAT <= percentile_98)


# deal with the negative depth
dat$depth_Storm_0157_f2[dat$depth_Storm_0157_f2 < 0] <- NA
dat$depth_Storm_1313_f2[dat$depth_Storm_1313_f2 < 0] <- NA
dat$depth_Storm_noMarsh_0157_f2[dat$depth_Storm_noMarsh_0157_f2 < 0] <- NA
dat$depth_Storm_noMarsh_1313_f2[dat$depth_Storm_noMarsh_1313_f2 < 0] <- NA



#get the data for prediction
Chatham <- dat %>%
  rename(Floor = story,
         Basement_crawl = basement)


###############################################
#predict the model
###############################################
Chatham_new_all <- Chatham

# Define the list of variable names
variable_names <- c("depth_Storm_0157_f2", "depth_Storm_1313_f2",
                    "depth_Storm_noMarsh_0157_f2", "depth_Storm_noMarsh_1313_f2")

# Define the list of model names
model_names <- c("model_frac_logit_all1", "model_frac_logit_all2", "model_frac_logit_all3")

# Loop through the water depth of each scenario
for (i in 1:4) {
  dataset <- Chatham
  dataset$Water_depth <- Chatham[[variable_names[i]]]  # Assign the Water_Depth variable

  # Loop through models
  for (j in 1:3) {
    model_name <- model_names[j]

    # Make predictions on the dataset using the current model
    predictions <- predict(get(model_name), newdata = dataset, type = "response")

    # Assign the predictions to a new column with a meaningful name
    new_col_name <- paste0(variable_names[i], "_", model_name)
    Chatham_new_all[[new_col_name]] <- predictions
  }
}

# Calculate the actual damage by multiplying the real estate value
# _1: water depth only; _2: no interactions; _3: with interactions
for (j in 1:3) {
  for (s in c("0157", "1313")) {
    Chatham_new_all[[paste0("damage", s, "_f2_", j)]] <-
      Chatham_new_all[[paste0("depth_Storm_", s, "_f2_model_frac_logit_all", j)]] * Chatham_new_all$REAL_ESTAT
    Chatham_new_all[[paste0("damage_noMarsh_", s, "_f2_", j)]] <-
      Chatham_new_all[[paste0("depth_Storm_noMarsh_", s, "_f2_model_frac_logit_all", j)]] * Chatham_new_all$REAL_ESTAT
  }
}


###############################################
# Check the aggregate marsh difference
###############################################
# Take the difference of the two histogram for the same storm
# Benefit of Marsh = (Damage without Marsh) − (Damage with Marsh)

# Model 2 (no interactions) and Model 3 (with interactions), Table 4 and Table A2
table4 <- data.frame()
for (j in 2:3) {
  Chatham_differences <- Chatham_new_all %>%
    mutate(damage0157_difference = (.data[[paste0("damage_noMarsh_0157_f2_", j)]] - .data[[paste0("damage0157_f2_", j)]]) / 1000, # Convert to 1k
           damage1313_difference = (.data[[paste0("damage_noMarsh_1313_f2_", j)]] - .data[[paste0("damage1313_f2_", j)]]) / 1000) %>%
    select(damage0157_difference, damage1313_difference)

  # Aggregate summary of storm damage reduction due to marsh
  total_damage_reduction <- Chatham_differences %>%
    summarize(
      # ---- number of households ----
      n_households_0157 = sum(!is.na(damage0157_difference)),
      n_households_1313 = sum(!is.na(damage1313_difference)),
      # ---- total marsh benefit ----
      total_damage0157_reduction = sum(damage0157_difference, na.rm = TRUE), # Total reduction for storm 0157
      total_damage1313_reduction = sum(damage1313_difference, na.rm = TRUE)  # Total reduction for storm 1313
    )

  # Calculate Average Damage Reduction due to Marsh
  average_damage_reduction <- Chatham_differences %>%
    summarize(
      average_damage0157_reduction = mean(damage0157_difference, na.rm = TRUE), # Average reduction for storm 0157
      average_damage1313_reduction = mean(damage1313_difference, na.rm = TRUE)  # Average reduction for storm 1313
    )

  print(paste("Model", j))
  print(total_damage_reduction)
  print(average_damage_reduction)

  for (s in c("0157", "1313")) {
    table4 <- rbind(table4, data.frame(
      storm      = s,
      method     = ifelse(j == 2, "NFIP-derived (without interactions)", "NFIP-derived (with interactions)"),
      households = total_damage_reduction[[paste0("n_households_", s)]],
      aggregate_benefit_1000 = total_damage_reduction[[paste0("total_damage", s, "_reduction")]],
      average_benefit_1000   = average_damage_reduction[[paste0("average_damage", s, "_reduction")]]))
  }
}

# USACE column (USACE depth-damage curves, $1000)
usace_damage <- read.csv("usace_result/Chatham_usace_damage.csv")
for (s in c("0157", "1313")) {
  b <- usace_damage[[paste0("damage.noMarsh_", s)]] - usace_damage[[paste0("damage.Marsh_", s)]]
  table4 <- rbind(table4, data.frame(storm = s, method = "USACE",
                                     households = sum(!is.na(b)),
                                     aggregate_benefit_1000 = sum(b, na.rm = TRUE),
                                     average_benefit_1000   = mean(b, na.rm = TRUE)))
}

# Table 4 (storm 0157) and Table A2 (storm 1313)
table4 <- table4 %>%
  arrange(storm) %>%
  mutate(aggregate_benefit_1000 = round(aggregate_benefit_1000, 1),   #paper reports USACE totals truncated (40,964, 26,587)
         average_benefit_1000   = round(average_benefit_1000, 2))
print(table4, row.names = FALSE)
write.csv(table4, paste0(output_path, "Table4_TableA2_benefits.csv"), row.names = FALSE)


# Create the Chatham_east dataset with all necessary transformations ($1000)
Chatham_east_all <- Chatham_new_all %>%
  mutate(damage0157_difference_2 = (damage_noMarsh_0157_f2_2 - damage0157_f2_2) / 1000, # Convert to 1k
         damage1313_difference_2 = (damage_noMarsh_1313_f2_2 - damage1313_f2_2) / 1000,
         damage0157_difference_3 = (damage_noMarsh_0157_f2_3 - damage0157_f2_3) / 1000, # Convert to 1k
         damage1313_difference_3 = (damage_noMarsh_1313_f2_3 - damage1313_f2_3) / 1000) %>%
  mutate(damage0157_f2_2 = damage0157_f2_2 / 1000,
         damage_noMarsh_0157_f2_2 = damage_noMarsh_0157_f2_2 / 1000,
         damage_noMarsh_1313_f2_2 = damage_noMarsh_1313_f2_2 / 1000,
         damage1313_f2_2 = damage1313_f2_2 / 1000,
         damage_noMarsh_0157_f2_3 = damage_noMarsh_0157_f2_3 / 1000,
         damage0157_f2_3 = damage0157_f2_3 / 1000,
         damage_noMarsh_1313_f2_3 = damage_noMarsh_1313_f2_3 / 1000,
         damage1313_f2_3 = damage1313_f2_3 / 1000)



write_xlsx(Chatham_east_all, 'simulation/Chatham_east_map.xlsx')


print("Table 4 and Table A2 saved to output/Table4_TableA2_benefits.csv")
print("house-level benefits saved to data/simulation/Chatham_east_map.xlsx")
