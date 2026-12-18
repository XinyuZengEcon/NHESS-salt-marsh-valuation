####################################################
###          Other numbers in the text           ###
####################################################
#1. cleaning funnel: raw -> 232,790 (Table 2, Table 3 col 1-2) -> 209,124 (Table 3 col 3-4)
#2. Section 3.1: storm 0157 flood depth and marsh-induced water-level reduction
#input:  FEMA_Open_claim/FimaNfipClaims.csv (OpenFEMA, not provided, see README)
#        Geographic_Data/us_counties/coastal_counties.RData, Geographic_Data/chatham/Chatham Boundary.shp
#        Geographic_Data/storm/Storm_0157/*.tif (simulated water depth rasters, available on request)
#output: output/sample_funnel.csv, output/Section3_1_water_levels.csv (if the inputs are in data/)

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

library(dplyr)
library(terra)


##############################
# 1. cleaning funnel (same order as 02_data_clean.R)
##############################
if (file.exists("FEMA_Open_claim/FimaNfipClaims.csv")) {

  claim_new <- read.csv("FEMA_Open_claim/FimaNfipClaims.csv")
  claim_new$proportion <- claim_new$buildingDamageAmount / claim_new$buildingPropertyValue
  N0 <- nrow(claim_new)

  # occupancyType==1  &  0<waterDepth<=8  &  0<=proportion<=1
  claim_new1 <- claim_new %>%
    filter(occupancyType == 1,
           waterDepth > 0 & waterDepth <= 8,
           proportion <= 1 & proportion >= 0)
  N1 <- nrow(claim_new1)

  # basement imputation, same as 02_data_clean.R
  claim_new2 <- claim_new1 %>%
    mutate(basementType = ifelse(is.na(basementEnclosureCrawlspaceType) & elevatedBuildingIndicator == 1,
                                 0, basementEnclosureCrawlspaceType)) %>%
    mutate(Basement_Crawl = ifelse(is.na(basementType), NA,
                                   ifelse(basementType %in% c(1,2,3,4), 1, 0))) %>%
    mutate(Basement_Crawl = ifelse(is.na(Basement_Crawl) &
                                     elevationCertificateIndicator %in% c("A","B"),
                                   1, Basement_Crawl)) %>%
    mutate(Basement_Crawl = case_when(
      is.na(Basement_Crawl) & locationOfContents %in% c(1,2) ~ 1,
      is.na(Basement_Crawl) & locationOfContents %in% c(3,4) ~ 0,
      TRUE ~ Basement_Crawl))

  # coastal-county merge -> east_coast_claims_county
  load("Geographic_Data/us_counties/coastal_counties.RData")
  coastal_counties$State    <- coastal_counties$STUSPS
  coastal_counties$FIPS     <- paste0(as.character(coastal_counties$STATEFP), as.character(coastal_counties$COUNTYFP))

  county <- merge(claim_new2, coastal_counties,
                  by.x = c("state","countyCode"), by.y = c("State","FIPS"))
  N2 <- nrow(county)   # 232,790

  # floors-only complete cases (Table 3 col 2) and model N for the basement specs (col 3-4)
  N_floors <- county %>%
    filter(!is.na(proportion), !is.na(waterDepth),
           !is.na(numberOfFloorsInTheInsuredBuilding)) %>% nrow()   # 232,297
  N3 <- county %>%
    filter(!is.na(proportion), !is.na(waterDepth),
           !is.na(numberOfFloorsInTheInsuredBuilding),
           !is.na(Basement_Crawl)) %>% nrow()   # 209,124

  funnel <- data.frame(
    Step = c("0. Raw claims",
             "1. Single-family, 0<depth<=8 ft, 0<=prop<=1",
             "2. Coastal-county merge",
             "3. Complete cases incl. floors",
             "4. Complete cases incl. basement"),
    N       = c(N0, N1, N2, N_floors, N3),
    Pct_of_raw = round(c(N0, N1, N2, N_floors, N3)/N0*100, 2)
  )
  print(funnel, row.names = FALSE)
  write.csv(funnel, paste0(output_path, "sample_funnel.csv"), row.names = FALSE)
  print("sample funnel saved to output/sample_funnel.csv")
} else {
  print("raw OpenFEMA claims file not in data/FEMA_Open_claim, sample funnel skipped")
}


##############################
# 2. Section 3.1: water-level reduction caused by marsh, storm 0157
##############################
#needs the simulated rasters (not shared, available on request)
if (file.exists("Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif")) {

  # Load rasters
  with_marsh <- rast("Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif")
  no_marsh   <- rast("Geographic_Data/storm/Storm_0157/maxele_depth_Storm_noMarsh_0157.tif")

  # Align no_marsh to with_marsh grid (larger extent + any grid mismatch)
  no_marsh_aln <- resample(no_marsh, with_marsh, method = "bilinear")

  # Clip to Chatham County
  #note: the boundary is in NAD27; project() needs the PROJ datum grids (downloaded automatically when online)
  chatham <- vect("Geographic_Data/chatham/Chatham Boundary.shp")
  if (!same.crs(chatham, with_marsh)) chatham <- project(chatham, with_marsh)
  with_marsh   <- mask(crop(with_marsh,   chatham), chatham)
  no_marsh_aln <- mask(crop(no_marsh_aln, chatham), chatham)

  # Reduction = no-marsh minus with-marsh, positive = marsh lowered water level
  reduction <- no_marsh_aln - with_marsh

  # Restrict to inundated cells: no-marsh depth > 0.1 m and with-marsh depth not missing
  wet <- !is.na(no_marsh_aln) & no_marsh_aln > 0.1 &
    !is.na(with_marsh)
  red_vals <- values(reduction)[values(wet) %in% TRUE]
  red_vals <- red_vals[is.finite(red_vals)]

  # Absolute reduction (m): mean 0.12, median 0.07, max 0.47
  print(data.frame(mean = mean(red_vals), median = median(red_vals), max = max(red_vals), n_cells = length(red_vals)))

  # Percent reduction relative to no-marsh depth (%): mean 6.9, median 3.6, max 77
  pct <- (reduction / no_marsh_aln) * 100
  pct_vals <- values(pct)[values(wet) %in% TRUE]
  pct_vals <- pct_vals[is.finite(pct_vals)]
  print(data.frame(mean = mean(pct_vals), median = median(pct_vals), max = max(pct_vals)))

  # flood depth WITHOUT marsh vegetation, inundated cells: mean 2.69, median 3.01, max 4.86
  # (with marsh vegetation: mean 2.57, median 2.90, max 4.54)
  storm_depth <- values(no_marsh_aln)[values(wet) %in% TRUE]
  storm_depth <- storm_depth[is.finite(storm_depth)]
  cat("Mean:", round(mean(storm_depth),2),
      "Median:", round(median(storm_depth),2),
      "Max:", round(max(storm_depth),2), "\n")

  sec31 <- data.frame(
    statistic = c("Reduction (m)", "Reduction (% of no-marsh depth)", "Depth without marsh (m)"),
    mean   = round(c(mean(red_vals), mean(pct_vals), mean(storm_depth)), 2),
    median = round(c(median(red_vals), median(pct_vals), median(storm_depth)), 2),
    max    = round(c(max(red_vals), max(pct_vals), max(storm_depth)), 2))
  write.csv(sec31, paste0(output_path, "Section3_1_water_levels.csv"), row.names = FALSE)
  print("Section 3.1 saved to output/Section3_1_water_levels.csv")
} else {
  print("water depth rasters not in data/Geographic_Data/storm, Section 3.1 statistics skipped")
}
