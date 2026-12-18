####################################################
###                 Data Clean                   ###
####################################################
#input:  FEMA_Open_claim/FimaNfipClaims.csv (OpenFEMA, not provided, see README)
#        Geographic_Data/us_counties/coastal_counties.RData
#output: claim_subset/east_coast_claims_all.csv.gz, claim_subset/east_coast_claims_county.csv.gz
#        summary statistics (Table 2)

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))

#needs the raw OpenFEMA claims file (not provided, about 1 GB); download it as described in README.md
if (!file.exists("FEMA_Open_claim/FimaNfipClaims.csv")) {
  stop("data/FEMA_Open_claim/FimaNfipClaims.csv not found; download it from OpenFEMA (see README.md)")
}
dir.create("claim_subset", showWarnings = FALSE)

library(dplyr)
library(psych)

########################################
#============Data Clean=================
########################################

#read the open FEMA dataset
#source:https://www.fema.gov/openfema-data-page/fima-nfip-redacted-claims-v2
claim_new <- read.csv("FEMA_Open_claim/FimaNfipClaims.csv")

#define the relative damage = building damage / property value *100
#Then proportion = building damage / property value
claim_new$relative_damage <- claim_new$buildingDamageAmount/claim_new$buildingPropertyValue *100
claim_new$proportion <- claim_new$buildingDamageAmount/claim_new$buildingPropertyValue
claim_new_na <- claim_new[is.na(claim_new$proportion), ]
nrow(claim_new_na)/nrow(claim_new)

# Check values where proportion is greater than 1 or less than 0
claim_new_clean <- claim_new[!is.na(claim_new$proportion), ]
out_of_range <- claim_new_clean[claim_new_clean$proportion < 0 | claim_new_clean$proportion > 1, ]

# percentage with out of range values
nrow(out_of_range)/nrow(claim_new)

#select occupancyType = 1 for single family residence
#following wing et al(2020), we think depths is recorded in units of feet; however, there are about 5% of anomaly data recorded in inch.
#Therefore, "we restrict our analysis to low (<8) integer values of depth where records in feet seem to dominate"
#inside the description of OpenFEMA Dataset, Depth of flood water in inches. But from analysis, we confirm that the water depth is in feet
#building damage shouldn't be bigger than the building value, set proportion <= 1
claim_new1 <- claim_new %>%
  filter(
    occupancyType == 1,
    waterDepth > 0 & waterDepth <= 8,
    proportion <= 1 & proportion >= 0
  )

#basement with unfinished basement and crawlspace
claim_new1 <- claim_new1 %>%
  mutate(Basement_Crawl = ifelse(is.na(basementEnclosureCrawlspaceType), NA, ifelse(basementEnclosureCrawlspaceType %in% c(1, 2,3,4), 1, 0)))

#===============================
#=====    Missing Data      ====
#===============================

table(claim_new1$basementEnclosureCrawlspaceType, useNA = "ifany")/nrow(claim_new1) #71.53% missing
table(claim_new1$numberOfFloorsInTheInsuredBuilding, useNA = "ifany")/nrow(claim_new1) #0.5% missing only
table(claim_new1$Basement_Crawl, useNA = "ifany")/nrow(claim_new1) #71.5% missing

#deal with the missing data: basement has about 71.5% missing for all claims
#impute the basement type for elevatedBuildingIndicator: Indicates whether a building meets the NFIP definition of an elevated building. 1 means no basement.
claim_new2<- claim_new1 %>%
  mutate(basementType = basementEnclosureCrawlspaceType)%>%
  mutate(basementType = ifelse(
    is.na(basementType) & elevatedBuildingIndicator == 1,
    0,
    basementType
  ))
table(claim_new2$basementType, useNA = "ifany")/nrow(claim_new2)

#update the new Basement_Crawl
claim_new2 <- claim_new2 %>%
  mutate(Basement_Crawl = ifelse(is.na(basementType), NA, ifelse(basementType %in% c(1, 2,3,4), 1, 0)))
table(claim_new2$Basement_Crawl, useNA = "ifany")/nrow(claim_new2)

#elevationCertificateIndicator A (basement or subgrade crawlspace) and B (fill or crawlspace)
claim_new2<- claim_new2%>%
  mutate(Basement_Crawl = ifelse(
    is.na(Basement_Crawl) & elevationCertificateIndicator %in% c("A", "B"),
    1,
    Basement_Crawl
  ))

table(claim_new2$Basement_Crawl, useNA = "ifany")/nrow(claim_new2)#59.3% missing

#locationOfContents 1-2 has underground space, 3-4 has no underground space
claim_new2 <- claim_new2 %>%
  mutate(Basement_Crawl = case_when(
    is.na(Basement_Crawl) & locationOfContents %in% c(1, 2) ~ 1,  # Basement present
    is.na(Basement_Crawl) & locationOfContents %in% c(3, 4) ~ 0,  # No basement
    TRUE ~ Basement_Crawl  # Keep existing values if no conditions match
  ))

table(claim_new2$Basement_Crawl, useNA = "ifany")/nrow(claim_new2)#12.95% missing


########################################
#============East Coast State===========
########################################

east_coast_claims_all <- claim_new2 %>%
  filter(
    state %in% c("ME", "NH", "MA", "RI", "CT", "NY", "NJ", "DE", "MD", "VA", "NC", "SC", "GA", "FL","PA","VT","DC"))
write.csv(east_coast_claims_all, gzfile('claim_subset/east_coast_claims_all.csv.gz'))   #gzip: GitHub limit is 100 MB per file


########################################
#============East Coast counties=======
########################################
load("Geographic_Data/us_counties/coastal_counties.RData")

#merge with coastal county
coastal_counties$State <- coastal_counties$STUSPS

coastal_counties$STATEFP <- as.character(coastal_counties$STATEFP)
coastal_counties$COUNTYFP <- as.character(coastal_counties$COUNTYFP)

coastal_counties$FIPS <- paste0(coastal_counties$STATEFP, coastal_counties$COUNTYFP)


# Merge the east coast claims with coastal counties
east_coast_claims_county <- merge(claim_new2, coastal_counties, by.x = c("state", "countyCode"), by.y = c("State", "FIPS"))#countyCode is the FIPS code

east_coast_claims_county <- east_coast_claims_county %>%
  select(-geometry)

write.csv(east_coast_claims_county, gzfile('claim_subset/east_coast_claims_county.csv.gz'))


#===============================
#=====  Table 2 summary     ====
#===============================
east_coast_claims_county$waterDepth_m <- east_coast_claims_county$waterDepth * 0.3048

d <- east_coast_claims_county[, c("proportion","waterDepth", "waterDepth_m","numberOfFloorsInTheInsuredBuilding", "Basement_Crawl")]
table2 <- describe(d, fast = TRUE)
print(table2)
write.csv(table2, file.path(path, "output/Table2_summary_statistics.csv"))


print("Table 2 saved to output/Table2_summary_statistics.csv")
print("claims sample saved to data/claim_subset/east_coast_claims_county.csv.gz")
