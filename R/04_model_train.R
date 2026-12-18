####################################################
###               Model Result                  ###
####################################################
#fractional logistic regression, water depth in meters (Table 3)
#input:  claim_subset/east_coast_claims_county.csv.gz
#output: output/model_results_meters_robust.html, output/marginal_effects_meters.html

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

packages <- c("dplyr","stargazer","sandwich","margins","lmtest")
lapply(packages, require, character.only = TRUE)


####################################
# Result for east coast county
####################################

east_coast_claims_county <- read.csv('claim_subset/east_coast_claims_county.csv.gz')

east_coast_claims_county <- east_coast_claims_county %>%
  rename( Floor = numberOfFloorsInTheInsuredBuilding,
         BasementC =Basement_Crawl )

# make the water depth in meter
east_coast_claims_county <- east_coast_claims_county %>%
  mutate(waterDepth_m = waterDepth * 0.3048)

# Fitting logistic regression models with waterDepth in meters
g1m <- glm(proportion ~ waterDepth_m,
           data = east_coast_claims_county,
           family = quasibinomial())

g2m <- glm(proportion ~ waterDepth_m + Floor,
           data = east_coast_claims_county,
           family = quasibinomial())

g3m <- glm(proportion ~ waterDepth_m + Floor + BasementC,
           data = east_coast_claims_county,
           family = quasibinomial())

g4m <- glm(proportion ~ waterDepth_m * Floor * BasementC,
           data = east_coast_claims_county,
           family = quasibinomial())

# Robust SEs (HC)
glm_robust1m <- coeftest(g1m, vcov = vcovHC(g1m, type = "HC"))
glm_robust2m <- coeftest(g2m, vcov = vcovHC(g2m, type = "HC"))
glm_robust3m <- coeftest(g3m, vcov = vcovHC(g3m, type = "HC"))
glm_robust4m <- coeftest(g4m, vcov = vcovHC(g4m, type = "HC"))

# view results
stargazer(glm_robust1m, glm_robust2m, glm_robust3m, glm_robust4m, type = "text")

# formatted HTML table for the paper, with the robust (HC) SEs above (Table 3)
stargazer(g1m, g2m, g3m, g4m,
          se    = list(glm_robust1m[, 2], glm_robust2m[, 2], glm_robust3m[, 2], glm_robust4m[, 2]),
          p     = list(glm_robust1m[, 4], glm_robust2m[, 4], glm_robust3m[, 4], glm_robust4m[, 4]),
          type  = "html",
          out   = paste0(output_path, "model_results_meters_robust.html"),
          title = "Fractional Logit Results (Water Depth in Meters)",
          dep.var.labels = "Proportion (building damage / value)",
          covariate.labels = c("Water Depth (m)", "# of Floors", "Basement",
                               "Water Depth (m) x # Floors",
                               "Water Depth (m) x Basement",
                               "# Floors x Basement",
                               "Water Depth (m) x # Floors x Basement"),
          add.lines = list(c("Link / Family", "logit / quasibinomial", "logit / quasibinomial",
                             "logit / quasibinomial", "logit / quasibinomial"))
)


# Marginal effects (per 1 meter)
mg1m <- margins(g1m); sg1m <- summary(mg1m)
mg2m <- margins(g2m); sg2m <- summary(mg2m)
mg3m <- margins(g3m); sg3m <- summary(mg3m)
mg4m <- margins(g4m); sg4m <- summary(mg4m)

stargazer(sg1m,sg2m,sg3m,sg4m,type = "text")

capture.output({
  cat("<h3>Average Marginal Effects per 1 meter</h3>\n")
  print(sg1m); print(sg2m); print(sg3m); print(sg4m)
}, file = paste0(output_path, "marginal_effects_meters.html"))


print("Table 3 coefficients saved to output/model_results_meters_robust.html")
print("Table 3 marginal effects saved to output/marginal_effects_meters.html")
