####################################################
###   Sensitivity of avoided damage (Table D4)   ###
###   and % reduction relative to no-marsh damage ###
####################################################
#input:  FEMA_Open_claim/FimaNfipClaims.csv (OpenFEMA, not provided, see README)
#        Geographic_Data/us_counties/coastal_counties.RData, Chatham_county/Chatham.xlsx,
#        usace_result/depth_dmg_fnl.csv, usace_result/Chatham_usace_damage.csv
#output: output/sensitivity_table.xlsx
#note: the NFIP models here are fit on claims with proportion > 0, as when Table D4 was made;
#      the baseline (30.2, 33.1, 41.0) is the same as Table 4 after rounding

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))

#needs the raw OpenFEMA claims file (not provided, about 1 GB); download it as described in README.md
if (!file.exists("FEMA_Open_claim/FimaNfipClaims.csv")) {
  stop("data/FEMA_Open_claim/FimaNfipClaims.csv not found; download it from OpenFEMA (see README.md)")
}
output_path <- file.path(path, "output/")

packages <- c("dplyr","readxl","writexl","betareg")
lapply(packages, require, character.only = TRUE)


##############################
# claims cleaning as a function (same steps as Data_Clean.R)
##############################
#read only the columns used below: the full file has 2.6 million claims and 70+ columns,
#and keeping all of them in memory slows the alternative samples (section 3) a lot
keep_cols <- c("occupancyType", "waterDepth", "buildingDamageAmount", "buildingPropertyValue",
               "basementEnclosureCrawlspaceType", "elevatedBuildingIndicator", "elevationCertificateIndicator",
               "locationOfContents", "numberOfFloorsInTheInsuredBuilding", "state", "countyCode",
               "censusTract", "yearOfLoss")
claim_raw <- as.data.frame(data.table::fread("FEMA_Open_claim/FimaNfipClaims.csv", select = keep_cols, integer64 = "double",
                                               na.strings = c("", "NA")))
gc()
claim_raw$proportion <- claim_raw$buildingDamageAmount/claim_raw$buildingPropertyValue

load("Geographic_Data/us_counties/coastal_counties.RData")
coastal_counties$State <- coastal_counties$STUSPS
coastal_counties$FIPS <- paste0(as.character(coastal_counties$STATEFP), as.character(coastal_counties$COUNTYFP))
coastal_key <- as.data.frame(coastal_counties)[, c("State","FIPS")]

#cap: max depth (ft); ambig: depth records 8-96 dropped ("drop") or read as inches ("inch")
#occ: occupancy codes for single family; bsmt_codes: basementEnclosureCrawlspaceType counted as basement
clean_claims <- function(cap = 8, ambig = "drop", occ = 1, bsmt_codes = 1:4) {
  d <- claim_raw %>%
    filter(occupancyType %in% occ,
           waterDepth > 0,
           proportion <= 1 & proportion >= 0) %>%
    mutate(waterDepth = ifelse(ambig == "inch" & waterDepth > 8 & waterDepth <= 96, waterDepth/12, waterDepth)) %>%
    filter(waterDepth <= cap)

  #basement imputation, same order as Data_Clean.R
  d <- d %>%
    mutate(basementType = ifelse(is.na(basementEnclosureCrawlspaceType) & elevatedBuildingIndicator == 1,
                                 0, basementEnclosureCrawlspaceType),
           Basement_Crawl = ifelse(is.na(basementType), NA, ifelse(basementType %in% bsmt_codes, 1, 0)),
           Basement_Crawl = ifelse(is.na(Basement_Crawl) & elevationCertificateIndicator %in% c("A", "B"), 1, Basement_Crawl),
           Basement_Crawl = case_when(
             is.na(Basement_Crawl) & locationOfContents %in% c(1, 2) ~ 1,
             is.na(Basement_Crawl) & locationOfContents %in% c(3, 4) ~ 0,
             TRUE ~ Basement_Crawl))

  merge(d, coastal_key, by.x = c("state", "countyCode"), by.y = c("State", "FIPS")) %>%
    rename(Water_depth = waterDepth,
           Floor = numberOfFloorsInTheInsuredBuilding,
           Basement_crawl = Basement_Crawl) %>%
    filter(proportion > 0)   # same estimation sample as Model_Simulation.R
}

fit_data <- clean_claims()
nrow(fit_data) #check: same as nrow(east_coast_claims_county2) in Model_Simulation.R

#fit the two NFIP specifications used in Table 4
fit_nfip <- function(d, family = quasibinomial()) {
  list(nointer = glm(proportion ~ Water_depth + Floor + Basement_crawl, data = d, family = family),
       inter   = glm(proportion ~ Water_depth * Floor * Basement_crawl, data = d, family = family))
}


##############################
# chatham data (same as Model_Simulation.R)
##############################
Single_house <- read_excel("Chatham_county/Chatham.xlsx") %>%
  filter(occtype %in% c("RES1-1SNB", "RES1-1SWB", "RES1-2SNB", "RES1-2SWB", "RES1-3SNB", "RES1-3SWB")) %>%
  mutate(Floor = as.numeric(substr(occtype, 6, 6)),
         Basement_crawl = ifelse(substr(occtype, 8, 8) == "W", 1, 0))

percentile_1  <- quantile(Single_house$REAL_ESTAT, probs = 0.01)
percentile_98 <- quantile(Single_house$REAL_ESTAT, probs = 0.98)

Chatham <- Single_house %>%
  filter(found_ht <= 8, REAL_ESTAT >= percentile_1, REAL_ESTAT <= percentile_98)

#depth above first floor (ft); shift_m shifts modeled water levels in BOTH scenarios
#note: properties dry in the model stay dry, so the shift only acts on inundated properties
prep <- function(storm = "0157", shift_m = 0) {
  Chatham %>%
    mutate(d_marsh   = (.data[[paste0("maxele_depth_Storm_", storm)]] + shift_m) * 3.28084 - found_ht,
           d_noMarsh = (.data[[paste0("maxele_depth_Storm_noMarsh_", storm)]] + shift_m) * 3.28084 - found_ht,
           d_marsh   = ifelse(d_marsh < 0, NA, d_marsh),
           d_noMarsh = ifelse(d_noMarsh < 0, NA, d_noMarsh))
}


##############################
# USACE curves (structure)
##############################
usace <- read.csv("usace_result/depth_dmg_fnl.csv", fileEncoding = "UTF-8-BOM") %>%
  filter(type == "structure")

#check: each stories x basement combination should have a curve
count(usace, stories_num, basement)

#USACE sample uses the property-value range of the USACE calculation, so the baseline matches Table 4 (40,964.6)
usace_min <- 21200
usace_max <- 1088100

usace_pred <- function(depth, floor, bsmt, interp = FALSE) {
  out <- rep(NA_real_, length(depth))
  for (s in 1:3) for (b in 0:1) {
    cv <- usace %>% filter(stories_num == s, basement == b, !is.na(Water.Height.ft), !is.na(pct_dmg_to_val)) %>% arrange(Water.Height.ft)
    if (nrow(cv) < 2) { warning(paste("no USACE curve for stories", s, "basement", b)); next }
    i  <- which(floor == s & bsmt == b & !is.na(depth))
    out[i] <- approx(cv$Water.Height.ft, cv$pct_dmg_to_val, xout = if (interp) depth[i] else round(depth[i]), rule = 2, ties = mean)$y / 100  #nearest foot as in the USACE calculation; interp: linear
  }
  out
}


##############################
# avoided damage ($1000)
##############################
# Benefit of Marsh = (Damage without Marsh) - (Damage with Marsh), properties wet in both scenarios
avoided <- function(pred, dat, value_mult = 1) {
  p_m <- pred(dat$d_marsh, dat)
  p_n <- pred(dat$d_noMarsh, dat)
  v   <- dat$REAL_ESTAT * value_mult / 1000
  ok  <- !is.na(p_m) & !is.na(p_n)
  c(benefit = sum((p_n - p_m)[ok] * v[ok]),
    damage_noMarsh = sum(p_n[ok] * v[ok]),
    n = sum(ok))
}

#predict only where depth is observed (betareg may drop NA rows in newdata)
nfip    <- function(model) function(depth, dat) {
  if (is.function(model)) return(model(depth, dat))   # e.g. fixed-effects predictions below
  out <- rep(NA_real_, length(depth)); ok <- !is.na(depth)
  out[ok] <- predict(model, newdata = mutate(dat[ok, ], Water_depth = depth[ok]), type = "response")
  out
}
usace_f <- function(depth, dat) usace_pred(depth, dat$Floor, dat$Basement_crawl)

#one row of the sensitivity table ($ million)
sens_row <- function(label, models, dat = prep(), value_mult = 1, with_usace = FALSE) {
  data.frame(Analysis     = label,
             NFIP_nointer = avoided(nfip(models$nointer), dat, value_mult)[["benefit"]] / 1000,
             NFIP_inter   = avoided(nfip(models$inter),   dat, value_mult)[["benefit"]] / 1000,
             USACE        = if (with_usace) avoided(usace_f, dat %>% filter(REAL_ESTAT >= usace_min, REAL_ESTAT <= usace_max), value_mult)[["benefit"]] / 1000 else NA)
}

base_models <- fit_nfip(fit_data)
base <- sens_row("Baseline", base_models, with_usace = TRUE)
base  #check: 30.2, 33.1, 41.0 (Table 4)

#USACE zeros come from rounding depth to the nearest foot: same foot with and without marsh -> same damage
#check: interpolate the USACE curve linearly between feet instead of rounding
usace_dat  <- prep() %>% filter(REAL_ESTAT >= usace_min, REAL_ESTAT <= usace_max)
usace_ben  <- function(interp) {
  p_n <- usace_pred(usace_dat$d_noMarsh, usace_dat$Floor, usace_dat$Basement_crawl, interp)
  p_m <- usace_pred(usace_dat$d_marsh,   usace_dat$Floor, usace_dat$Basement_crawl, interp)
  (p_n - p_m) * usace_dat$REAL_ESTAT / 1000          # $1000 per property
}
usace_round  <- usace_ben(FALSE)
usace_interp <- usace_ben(TRUE)
data.frame(method   = c("rounded (Table 4)", "interpolated"),
           benefit_million = c(sum(usace_round, na.rm = TRUE), sum(usace_interp, na.rm = TRUE)) / 1000,
           n        = c(sum(!is.na(usace_round)), sum(!is.na(usace_interp))),
           zero     = c(sum(usace_round == 0, na.rm = TRUE), sum(usace_interp == 0, na.rm = TRUE)),
           negative = c(sum(usace_round < 0, na.rm = TRUE), sum(usace_interp < 0, na.rm = TRUE)))
#depth reduction at properties (ft): how many are below half a foot?
summary(usace_dat$d_noMarsh - usace_dat$d_marsh)
mean(abs(usace_dat$d_noMarsh - usace_dat$d_marsh) < 0.5, na.rm = TRUE)


##############################
# 1. bootstrap, resampling census tracts
##############################
#2 glm per draw (about 2-3 sec each); draws run in parallel on Mac/Linux, one at a time on Windows
R <- 500
boot_data <- fit_data %>%
  mutate(tract = ifelse(is.na(censusTract), paste0("cty", countyCode), censusTract)) %>%
  select(proportion, Water_depth, Floor, Basement_crawl, tract)
tract_rows <- split(seq_len(nrow(boot_data)), boot_data$tract)
dat0157 <- prep()

#draw all resampled tracts first (same draws as a sequential loop with this seed), then fit in parallel
set.seed(123)
draws <- lapply(1:R, function(b) sample(length(tract_rows), replace = TRUE))

n_cores <- ifelse(.Platform$OS.type == "windows", 1, min(4, parallel::detectCores() - 1))
print(paste("bootstrap:", R, "draws on", n_cores, "cores, started", format(Sys.time(), "%H:%M")))
boot_res <- do.call(rbind, parallel::mclapply(draws, function(dr) {
  idx <- unlist(tract_rows[dr], use.names = FALSE)
  m   <- fit_nfip(boot_data[idx, ])
  c(nointer = avoided(nfip(m$nointer), dat0157)[["benefit"]] / 1000,
    inter   = avoided(nfip(m$inter),   dat0157)[["benefit"]] / 1000)
}, mc.cores = n_cores))
print(paste("bootstrap finished", format(Sys.time(), "%H:%M")))

boot_ci <- apply(boot_res, 2, quantile, probs = c(0.025, 0.975))
boot_ci


##############################
# 2. depth shift by validation error
##############################
#larger of the two RMSEs at the Fort Pulaski gauge (Hurricane Irma, 0.32 m; Figure 3)
rmse_val <- 0.32
shift_rows <- rbind(
  sens_row("Depth +0.32 m", base_models, prep(shift_m =  rmse_val), with_usace = TRUE),
  sens_row("Depth -0.32 m", base_models, prep(shift_m = -rmse_val), with_usace = TRUE))


##############################
# 3. alternative NFIP samples
##############################
#occupancyType 11 = single-family residence under the newer NFIP coding
alt_samples <- list(
  "Depth cap 6 ft"                    = clean_claims(cap = 6),
  "Depth cap 10 ft"                   = clean_claims(cap = 10),
  "Ambiguous depth read as inches"    = clean_claims(ambig = "inch"),
  "Basement: finished/unfinished only" = clean_claims(bsmt_codes = 1:2),
  "Basement: finished only"           = clean_claims(bsmt_codes = 1),
  "Single family: occupancy 1 and 11" = clean_claims(occ = c(1, 11))
)
sapply(alt_samples, nrow)

sample_rows <- do.call(rbind, lapply(names(alt_samples), function(s) sens_row(s, fit_nfip(alt_samples[[s]]))))


##############################
# 4. OLS
##############################
ols_rows <- sens_row("OLS (linear probability)", fit_nfip(fit_data, family = gaussian()))


##############################
# 4b. beta regression (same models as Appendix D, Table D1)
##############################
#extended beta (exceedance parameter nu) handles claims at 0 or 1; needs betareg >= 3.2
#takes a few minutes on ~200k claims
fit_beta <- function(d) {
  list(nointer = betareg(proportion ~ Water_depth + Floor + Basement_crawl, data = d, dist = "xbetax"),
       inter   = betareg(proportion ~ Water_depth * Floor * Basement_crawl, data = d, dist = "xbetax"))
}
beta_models <- fit_beta(fit_data %>% filter(!is.na(Basement_crawl), !is.na(Floor)))
lapply(beta_models, coef)   #check signs against Table D1 (depth in feet here, meters in D1)

beta_rows <- sens_row("Beta regression", beta_models)


##############################
# sensitivity table
##############################
boot_rows <- data.frame(Analysis = c("Bootstrap 2.5%", "Bootstrap 97.5%"),
                        NFIP_nointer = boot_ci[, "nointer"],
                        NFIP_inter   = boot_ci[, "inter"],
                        USACE = NA)

sens <- rbind(base, boot_rows, shift_rows, sample_rows, ols_rows, beta_rows) %>%   # FE benefits not reported (no year effect for a synthetic storm), see Table D3
  mutate(pct_nointer = (NFIP_nointer / base$NFIP_nointer - 1) * 100,
         pct_inter   = (NFIP_inter   / base$NFIP_inter   - 1) * 100,
         pct_usace   = (USACE        / base$USACE        - 1) * 100)
rownames(sens) <- NULL

print(sens %>% mutate(across(where(is.numeric), ~ round(.x, 1))))

#range across all alternatives and the largest source of variation
range(unlist(sens[, c("NFIP_nointer","NFIP_inter","USACE")]), na.rm = TRUE)
sens %>% arrange(desc(pmax(abs(pct_nointer), abs(pct_inter), na.rm = TRUE))) %>% select(Analysis, pct_nointer, pct_inter) %>% head(3)

write_xlsx(sens, paste0(output_path, "sensitivity_table.xlsx"))


##############################
# % reduction relative to no-marsh damage (abstract, Section 3.3)
##############################
pct_reduction <- function(storm) {
  dat <- prep(storm)
  a1  <- avoided(nfip(base_models$nointer), dat)
  a2  <- avoided(nfip(base_models$inter),   dat)
  data.frame(storm = storm,
             NFIP_nointer = a1[["benefit"]] / a1[["damage_noMarsh"]] * 100,
             NFIP_inter   = a2[["benefit"]] / a2[["damage_noMarsh"]] * 100)
}
pct_nfip <- rbind(pct_reduction("0157"), pct_reduction("1313"))

#USACE estimates
chatham_usace_damage <- read.csv("usace_result/Chatham_usace_damage.csv")
pct_nfip$USACE <- sapply(pct_nfip$storm, function(s) {
  n <- chatham_usace_damage[[paste0("damage.noMarsh_", s)]]
  m <- chatham_usace_damage[[paste0("damage.Marsh_", s)]]
  sum(n - m, na.rm = TRUE) / sum(n[!is.na(m)], na.rm = TRUE) * 100
})

pct_nfip


print("Table D4 saved to output/sensitivity_table.xlsx")
