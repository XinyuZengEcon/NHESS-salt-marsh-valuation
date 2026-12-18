####################################################
###  Marsh benefit by race and poverty quartile  ###
####################################################
#Table 5 (race) and Table 6 (poverty), storm 0157
#NFIP benefit  = damage0157_difference_3 (with interactions, $1000)
#USACE benefit = damage.noMarsh_0157 - damage.Marsh_0157 ($1000)
#quartiles are based on the distribution of the tract share across houses, not 0-25% share
#input:  simulation/Chatham_east_map.xlsx, usace_result/Chatham_usace_damage.csv, claim_subset/east_coast_claims_all.csv.gz,
#        Geographic_Data/census/race.shp, Geographic_Data/census/poverty.shp,
#        claim_subset/east_coast_claims_county.csv.gz
#output: output/Table5_Table6_benefits_by_quartile.csv, output/Section3_3_3_5_statistics.csv

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

# Load necessary libraries
library(readxl)
library(sf)
library(dplyr)
library(tidyr)


###################################
#        average damage per claim (Section 3.3)
#        (NFIP)
###################################

#east coast states (27,177)
east_coast_claims_all <- read.csv("claim_subset/east_coast_claims_all.csv.gz")
avg_claim_east <- sum(east_coast_claims_all$buildingDamageAmount)/nrow(east_coast_claims_all)

#coastal counties
east_coast_claims_county <- read.csv("claim_subset/east_coast_claims_county.csv.gz")
avg_claim_county <- sum(east_coast_claims_county$buildingDamageAmount)/nrow(east_coast_claims_county)

# Keep only Chatham County (19,022)
east_coast_claims_chatham <- east_coast_claims_county %>%
  filter(countyCode == 13051)
avg_claim_chatham <- sum(east_coast_claims_chatham$buildingDamageAmount)/nrow(east_coast_claims_chatham)



###############################
#       helper functions
###############################

# spatial join: merge house locations with race and poverty data based on spatial relationship
join_census <- function(points_sf) {
  #load the race map from census tract
  race <- st_read("Geographic_Data/census/race.shp", quiet = TRUE) %>%
    mutate(across(where(is.numeric), ~replace_na(.x, 0)))
  poverty <- st_read("Geographic_Data/census/poverty.shp", quiet = TRUE)

  #match the CRS to the house points
  race_aligned <- st_transform(race, crs = st_crs(points_sf))
  poverty_aligned <- st_transform(poverty, crs = st_crs(points_sf))

  points_sf %>%
    st_join(race_aligned, join = st_within) %>%
    filter(!is.na(Blck_pr)) %>%
    st_join(poverty_aligned, join = st_within) %>%
    mutate(poverty_rate = poverty/100)
}

# Create quantile groups for Black, White and poverty
make_quantiles <- function(data) {
  black_quantiles <- quantile(data$Blck_pr, probs = c(0, 0.25, 0.5, 0.75, 1), na.rm = TRUE)
  white_quantiles <- quantile(data$Wht_prc, probs = c(0, 0.25, 0.5, 0.75, 1), na.rm = TRUE)
  poverty_quantiles <- quantile(data$poverty_rate, probs = c(0, 0.25, 0.5, 0.75, 1), na.rm = TRUE)
  labs <- c("0%-25%", "25%-50%", "50%-75%", "75%-100%")

  data %>%
    mutate(black_quantile_group = cut(Blck_pr, breaks = black_quantiles, include.lowest = TRUE, labels = labs),
           white_quantile_group = cut(Wht_prc, breaks = white_quantiles, include.lowest = TRUE, labels = labs),
           poverty_quantile_group = cut(poverty_rate, breaks = poverty_quantiles, include.lowest = TRUE, labels = labs))
}

# Function to calculate aggregated and average marsh benefits by quantile group
# households with benefit (%) = affected households / all households in the quantile group
# standardized mean = mean of benefit / house value * sample mean house value (all houses)
calculate_benefits <- function(data, quantile_column, benefit) {
  data <- st_drop_geometry(data)
  mean_value <- mean(data$REAL_ESTAT, na.rm = TRUE)
  data %>%
    group_by(!!sym(quantile_column)) %>%
    summarize(
      households = sum(!is.na(.data[[benefit]])),  # Count number of affected households
      aggregated_benefit = sum(.data[[benefit]], na.rm = TRUE),  
      average_benefit = mean(.data[[benefit]], na.rm = TRUE),  
      weighted_average_benefit = sum(.data[[benefit]] * REAL_ESTAT, na.rm = TRUE) / sum(REAL_ESTAT[!is.na(.data[[benefit]])], na.rm = TRUE),  # Weighted by house value
      standardized_benefit = mean(.data[[benefit]] / REAL_ESTAT * mean_value, na.rm = TRUE),  # standardized to the sample mean house value
      households_with_benefit = 100 * households / n()
    ) %>%
    rename(quantile_group = !!sym(quantile_column))
}

#note: a few houses (21 NFIP, 6 USACE) are in tracts without poverty data (NA group),
#so the poverty table totals are slightly below Table 4


###################################
#        Table 5 and 6, Panel B
#        (NFIP)
###################################
# Load the Chatham house location data from the Excel file
chatham <- read_excel("simulation/Chatham_east_map.xlsx")

# Convert house location data to an sf object with appropriate coordinates
chatham_sf <- st_as_sf(chatham, coords = c("x", "y"), crs = 4326, agr = "constant")

chatham_nfip <- chatham_sf %>%
  join_census() %>%
  make_quantiles()

nfip_tables <- list(
  black_benefits = calculate_benefits(chatham_nfip, "black_quantile_group", "damage0157_difference_3"),
  white_benefits = calculate_benefits(chatham_nfip, "white_quantile_group", "damage0157_difference_3"),
  poverty_benefits = calculate_benefits(chatham_nfip, "poverty_quantile_group", "damage0157_difference_3")
)
print(nfip_tables)


###################################
#        Table 5 and 6, Panel A
#        (USACE)
###################################

chatham_usace_damage <- read.csv("usace_result/Chatham_usace_damage.csv") %>%
  mutate(marsh_benefit0157 = damage.noMarsh_0157 - damage.Marsh_0157)

# Convert house location data to an sf object with appropriate coordinates
chatham_usace_sf <- st_as_sf(chatham_usace_damage, coords = c("x", "y"), crs = 4326, agr = "constant")

chatham_usace <- chatham_usace_sf %>%
  join_census() %>%
  make_quantiles()

usace_tables <- list(
  black_benefits = calculate_benefits(chatham_usace, "black_quantile_group", "marsh_benefit0157"),
  white_benefits = calculate_benefits(chatham_usace, "white_quantile_group", "marsh_benefit0157"),
  poverty_benefits = calculate_benefits(chatham_usace, "poverty_quantile_group", "marsh_benefit0157")
)
print(usace_tables)

# Table 5 (Black and White share) and Table 6 (poverty), both panels in one file
table5_6 <- bind_rows(
  bind_rows(usace_tables, .id = "group") %>% mutate(panel = "A. USACE"),
  bind_rows(nfip_tables,  .id = "group") %>% mutate(panel = "B. NFIP-derived (with interactions)")) %>%
  mutate(table = ifelse(group == "poverty_benefits", "Table 6", "Table 5")) %>%
  select(table, panel, group, everything()) %>%
  mutate(across(where(is.numeric), ~round(.x, 2)))
write.csv(table5_6, paste0(output_path, "Table5_Table6_benefits_by_quartile.csv"), row.names = FALSE)


###################################
# pearson correlation (Section 3.5)
###################################

# poverty rate and NFIP marsh benefit (0.028)
r_poverty <- cor(chatham_nfip$damage0157_difference_3, chatham_nfip$poverty_rate,
                 use = "complete.obs", method = "pearson")

# Black share and NFIP marsh benefit among affected households (0.29)
r_black <- cor(chatham_nfip$damage0157_difference_3, chatham_nfip$Blck_pr,
               use = "complete.obs", method = "pearson")

# white share and poverty rate
print(cor.test(chatham_nfip$Wht_prc,
               chatham_nfip$poverty_rate,
               use = "complete.obs",
               method = "pearson"))


###################################
# ground elevation and flooding (Section 3.5)
###################################
#grnd_elv_m: NSI ground elevation (m); a house is flooded if the simulated water depth with marsh is > 0
elev <- chatham_nfip %>%
  st_drop_geometry() %>%
  mutate(majority_black = Blck_pr > 50,
         flooded = !is.na(maxele_depth_Storm_0157) & maxele_depth_Storm_0157 > 0)

#median ground elevation: 5.7 m in majority-Black tracts, 4.7 m in other tracts
elev_tab <- elev %>%
  group_by(majority_black) %>%
  summarize(houses = n(), median_ground_elevation = median(grnd_elv_m, na.rm = TRUE))
print(elev_tab)

#share flooded: about 2% above 5 m, about 75% below 4 m
flooded_above5 <- mean(elev$flooded[elev$grnd_elv_m > 5], na.rm = TRUE)
flooded_below4 <- mean(elev$flooded[elev$grnd_elv_m < 4], na.rm = TRUE)


###################################
# numbers in Sections 3.3 and 3.5
###################################
stats_3_5 <- data.frame(
  statistic = c("Average building damage per claim, East Coast states ($)",
                "Average building damage per claim, coastal counties ($)",
                "Average building damage per claim, Chatham County ($)",
                "Pearson r, NFIP benefit and poverty rate",
                "Pearson r, NFIP benefit and Black share",
                "Median ground elevation, majority-Black tracts (m)",
                "Median ground elevation, other tracts (m)",
                "Share flooded, ground elevation above 5 m",
                "Share flooded, ground elevation below 4 m"),
  value = as.character(c(round(avg_claim_east), round(avg_claim_county), round(avg_claim_chatham),
            round(r_poverty, 3), round(r_black, 3),
            round(elev_tab$median_ground_elevation[elev_tab$majority_black %in% TRUE], 1),
            round(elev_tab$median_ground_elevation[elev_tab$majority_black %in% FALSE], 1),
            round(flooded_above5, 3), round(flooded_below4, 3))))
print(stats_3_5, row.names = FALSE)
write.csv(stats_3_5, paste0(output_path, "Section3_3_3_5_statistics.csv"), row.names = FALSE)


print("Tables 5 and 6 saved to output/Table5_Table6_benefits_by_quartile.csv")
print("Sections 3.3 and 3.5 saved to output/Section3_3_3_5_statistics.csv")
