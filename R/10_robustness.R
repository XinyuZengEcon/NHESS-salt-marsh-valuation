####################################################
###              Model and Robust                ###
####################################################
#Table D1: beta regression, water depth in meters
#Table D2: NFIP-derived vs USACE functions on the same held-out claims
#Table D3: fractional logit with state/county and year fixed effects
#input:  claim_subset/east_coast_claims_county.csv.gz, usace_result/depth_dmg_fnl.csv
#output: output/beta_regression_results_meter.docx (Table D1), output/TableD2_out_of_sample.csv,
#        output/TableD3_fixed_effects.csv

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

packages <- c("dplyr","caret","fixest","betareg","modelsummary","flextable")
lapply(packages, require, character.only = TRUE)

east_coast_claims_county <- read.csv('claim_subset/east_coast_claims_county.csv.gz')

#variable rename
east_coast_claims_county <- east_coast_claims_county %>%
  rename(Water_depth = waterDepth,
         Floor = numberOfFloorsInTheInsuredBuilding,
         Basement_crawl   =Basement_Crawl )

#remove the missing data before fitting the model (same sample as Table 3, col 3-4)
clean_data <- east_coast_claims_county[complete.cases(east_coast_claims_county[, c("proportion", "Water_depth", "Floor", "Basement_crawl")]),]

# Convert Water_depth to meters (1 foot = 0.3048 m)
clean_data <- clean_data %>%
  mutate(Water_depth_m = Water_depth * 0.3048)


#######################
# 1. beta regression (Table D1)
######################
#extended beta (exceedance parameter nu) handles claims at 0 or 1; needs betareg >= 3.2
#takes a few minutes on ~200k claims

# Run beta regressions with Water_depth in meters
model_beta_all1 <- betareg(proportion ~ Water_depth_m,
                           data = clean_data)
model_beta_all2 <- betareg(proportion ~ Water_depth_m + Floor,
                           data = clean_data)
model_beta_all3 <- betareg(proportion ~ Water_depth_m + Floor + Basement_crawl,
                           data = clean_data)
model_beta_all4 <- betareg(proportion ~ Water_depth_m * Floor * Basement_crawl,
                           data = clean_data)

models <- list(
  "(1) Water depth"      = model_beta_all1,
  "(2) + Floor"          = model_beta_all2,
  "(3) + Basement"       = model_beta_all3,
  "(4) + Interactions"   = model_beta_all4
)

ms <- modelsummary(models,
                   output = "flextable",
                   stars = TRUE,
                   coef_map = c("Water_depth_m" = "Water depth(m)",
                                "Floor" = "Floor",
                                "Basement_crawl" = "Basement crawl",
                                "Water_depth_m:Floor" = "Water depth × Floor",
                                "Water_depth_m:Basement_crawl" = "Water depth × Basement crawl",
                                "Floor:Basement_crawl" = "Floor × Basement crawl",
                                "Water_depth_m:Floor:Basement_crawl" = "Water depth × Floor × Basement",
                                "(phi)" = "Phi (precision)",
                                "Log(nu)" = "Exceedance ν (log)"),
                   gof_map = c("nobs", "logLik"))

# Save directly to Word
save_as_docx("Beta Regression Results" = ms, path = paste0(output_path, "beta_regression_results_meter.docx"))


##################################
# 2. fixed effects (Table D3)
##################################
#state, county, year FE absorb differences across locations and events
#FE are not used for the benefit calculation: no counterpart for a synthetic storm
f3    <- proportion ~ Water_depth_m + Floor + Basement_crawl
f4    <- proportion ~ Water_depth_m * Floor * Basement_crawl
f3_sy <- proportion ~ Water_depth_m + Floor + Basement_crawl | state + yearOfLoss
f3_cy <- proportion ~ Water_depth_m + Floor + Basement_crawl | countyCode + yearOfLoss
f4_cy <- proportion ~ Water_depth_m * Floor * Basement_crawl | countyCode + yearOfLoss
f0_cy <- proportion ~ 1 | countyCode + yearOfLoss   #county and year FE only (last column of Table D3)

fe_models <- list(
  "(3)"                = feglm(f3,    data = clean_data, family = quasibinomial()),
  "(3) state+year FE"  = feglm(f3_sy, data = clean_data, family = quasibinomial()),
  "(3) county+year FE" = feglm(f3_cy, data = clean_data, family = quasibinomial()),
  "(4)"                = feglm(f4,    data = clean_data, family = quasibinomial()),
  "(4) county+year FE" = feglm(f4_cy, data = clean_data, family = quasibinomial()),
  "county+year FE only" = feglm(f0_cy, data = clean_data, family = quasibinomial())
)

#cluster by county (Table D3)
#in-sample R2 in Table D3 = squared correlation of fitted and observed values
tableD3 <- etable(fe_models, cluster = ~countyCode, fitstat = ~ n + sq.cor)
print(tableD3)
write.csv(tableD3, paste0(output_path, "TableD3_fixed_effects.csv"))

#average marginal effect of water depth (per 1 m), same as Table 3
ame_depth <- function(m) {
  if (!"Water_depth_m" %in% names(coef(m))) return(NA)   #FE-only model
  mu <- fitted(m)
  X  <- model.matrix(m, type = "rhs")
  b  <- function(v) ifelse(v %in% names(coef(m)), coef(m)[v], 0)
  #d(eta)/d(depth), including interactions
  slope <- b("Water_depth_m") +
    b("Water_depth_m:Floor") * X[, "Floor"] +
    b("Water_depth_m:Basement_crawl") * X[, "Basement_crawl"] +
    b("Water_depth_m:Floor:Basement_crawl") * X[, "Floor"] * X[, "Basement_crawl"]
  mean(mu * (1 - mu) * slope)
}

print(round(sapply(fe_models, ame_depth), 3))
#compare with 0.063 (col 3) and 0.065 (col 4) in Table 3



##################################
# 3. NFIP vs USACE on the same held-out claims (Table D2)
##################################
#same 80/20 split as 05_model_validation.R
set.seed(123)
random_sample <- createDataPartition(clean_data$proportion, p = 0.8, list = FALSE)
training_dataset <- clean_data[random_sample, ]
testing_dataset  <- clean_data[-random_sample, ]

m3 <- glm(proportion ~ Water_depth + Floor + Basement_crawl, data = training_dataset, family = quasibinomial())
m4 <- glm(proportion ~ Water_depth * Floor * Basement_crawl, data = training_dataset, family = quasibinomial())


#USACE structure curves (depth in ft, % damage to structure value)
usace <- read.csv("usace_result/depth_dmg_fnl.csv", fileEncoding = "UTF-8-BOM") %>%
  filter(type == "structure")

#check: each stories x basement combination should have a curve
count(usace, stories_num, basement)

#USACE curve by stories and basement
usace_pred <- function(depth, floor, bsmt) {
  out <- rep(NA_real_, length(depth))
  for (s in 1:3) for (b in 0:1) {
    cv <- usace %>% filter(stories_num == s, basement == b, !is.na(Water.Height.ft), !is.na(pct_dmg_to_val)) %>% arrange(Water.Height.ft)
    if (nrow(cv) < 2) { warning(paste("no USACE curve for stories", s, "basement", b)); next }
    i  <- which(floor == s & bsmt == b & !is.na(depth))
    out[i] <- approx(cv$Water.Height.ft, cv$pct_dmg_to_val, xout = round(depth[i]), rule = 2, ties = mean)$y / 100  #nearest foot, as in the USACE calculation
  }
  out
}

#USACE curves only defined for 1-3 stories (NFIP floor codes 4-6 are split-level/mobile/townhouse)
#keep claims with a USACE prediction so all models are compared on the same claims
test_usace <- testing_dataset %>%
  filter(Floor %in% 1:3) %>%
  mutate(usace = usace_pred(Water_depth, Floor, Basement_crawl)) %>%
  filter(!is.na(usace))

#out-of-sample errors on the same claims
oos <- function(pred, obs) {
  data.frame(R2 = R2(pred, obs), RMSE = RMSE(pred, obs), MAE = MAE(pred, obs),
             mean_pred = mean(pred), mean_obs = mean(obs))
}

#Table D2 reports NFIP (4), the specification with interactions; USACE MAE 0.1765 is reported as 0.176
#test_usace has no three-story buildings with a basement (no USACE curve), so N = 35,596
oos_table <- rbind(
  "NFIP (3)"         = oos(predict(m3, test_usace, type = "response"), test_usace$proportion),
  "NFIP (4)"         = oos(predict(m4, test_usace, type = "response"), test_usace$proportion),
  "USACE"            = oos(test_usace$usace, test_usace$proportion)
)

#error by depth bin (m), where the two curves differ
oos_bin <- test_usace %>%
  mutate(nfip4 = predict(m4, test_usace, type = "response"),
         depth_bin = cut(Water_depth * 0.3048, breaks = c(0, 0.5, 1, 1.5, 2, 2.5))) %>%
  group_by(depth_bin) %>%
  summarize(n = n(),
            MAE_nfip4 = mean(abs(nfip4 - proportion)),
            MAE_usace = mean(abs(usace - proportion)),
            obs = mean(proportion),
            mean_nfip4 = mean(nfip4), mean_usace = mean(usace))

print(round(oos_table, 4))
print(oos_bin)
write.csv(round(oos_table, 4), paste0(output_path, "TableD2_out_of_sample.csv"))

#USACE R2 within each stories x basement type
#if USACE R2 is close to NFIP within types, the low overall R2 comes from differences across types
#(Basement_crawl includes crawlspaces, which get the USACE basement curve)
test_usace %>%
  mutate(nfip4 = predict(m4, test_usace, type = "response")) %>%
  group_by(Floor, Basement_crawl) %>%
  summarize(n = n(),
            r2_nfip4 = cor(nfip4, proportion)^2,
            r2_usace = cor(usace, proportion)^2,
            obs = mean(proportion), mean_nfip4 = mean(nfip4), mean_usace = mean(usace),
            .groups = "drop")


print("Table D1 (beta regression) saved to output/beta_regression_results_meter.docx")
print("Table D2 (out of sample) saved to output/TableD2_out_of_sample.csv")
print("Table D3 (fixed effects) saved to output/TableD3_fixed_effects.csv")
