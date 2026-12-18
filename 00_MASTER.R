####################################################
###       MASTER SCRIPT FOR MAIN RESULTS         ###
####################################################
# Replication code for:
# Zeng, X., Long, D., Hashida, Y., and Bilskie, M. V.: Comparing Engineering- and
# Claims-Based Valuations of Salt Marsh Flood Protection: Evidence from Chatham County,
# Georgia, Nat. Hazards Earth Syst. Sci.
#
# set path to the replication folder (the folder that holds this script)
# all scripts read from path/data and write to path/output
path <- "C:/files/NHESS_code"

setwd(path)
dir.create(file.path(path, "output"), showWarnings = FALSE)

# Load Package
packages <- c("dplyr", "tidyr", "readxl", "writexl", "openxlsx", "psych", "stargazer",
              "sandwich", "lmtest", "margins", "caret", "fixest", "betareg",
              "modelsummary", "flextable", "sf", "terra", "tidycensus",
              "rnaturalearth", "ggplot2", "scales","broom","data.table")
#install.packages(packages)

#steps 01-03 rebuild the processed data from the raw sources; their outputs are provided in data/
#uncomment to rerun them (02 needs the OpenFEMA claims file, 03 needs a Census API key, see README.md)

#find coastal counties (Geographic_Data/us_counties/coastal_counties.RData)
#source(file.path(path, "R/01_coastal_counties.R"), print.eval = TRUE)

#data cleaning: NFIP claims -> claim_subset/east_coast_claims_county.csv.gz (Table 2)
#source(file.path(path, "R/02_data_clean.R"), print.eval = TRUE)

#race and poverty by census tract (Geographic_Data/census)
#source(file.path(path, "R/03_census_tract.R"), print.eval = TRUE)

#train model: fractional logit (Table 3)
source(file.path(path, "R/04_model_train.R"), print.eval = TRUE)

#model validation: out-of-sample R2, RMSE, MAE (Table 3)
source(file.path(path, "R/05_model_validation.R"), print.eval = TRUE)

#prediction and simulation: marsh benefit for storm 0157 and 1313 (Table 4, Table A2)
source(file.path(path, "R/06_model_simulation.R"), print.eval = TRUE)

#USACE damage estimates -> usace_result/Chatham_usace_damage.csv (Table 4, USACE column)
#Chatham_usace_damage.csv is provided in data/; 11_sensitivity.R recomputes the USACE total as a check
#source(file.path(path, "R/07_usace_combine.R"), print.eval = TRUE)

#marsh benefit and demographic relationship (Tables 5 and 6)
source(file.path(path, "R/08_socioeconomic_tables.R"), print.eval = TRUE)

#figures 5, 8, 9 and C1 (C1 only if the raw OpenFEMA claims file is in data/)
source(file.path(path, "R/09_figures.R"), print.eval = TRUE)

#robustness: beta regression, fixed effects, NFIP vs USACE out of sample (Tables D1-D3)
source(file.path(path, "R/10_robustness.R"), print.eval = TRUE)

#sensitivity of avoided damage (Table D4) and % reduction
#needs the raw OpenFEMA claims file; bootstrap takes a while
#source(file.path(path, "R/11_sensitivity.R"), print.eval = TRUE)

#other numbers in the text (sample sizes, Section 3.1 water-level statistics)
#parts that need the raw claims or the water depth rasters are skipped if the files are not in data/
source(file.path(path, "R/12_other_stats.R"), print.eval = TRUE)

#maps (Figures 6, 10, 11, B1, B2) are made in python, see python/ and README.md


print("Replication of main results complete")
