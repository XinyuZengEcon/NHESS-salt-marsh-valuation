# Replication code: salt marsh flood protection in Chatham County, Georgia

Code and processed data for:

Zeng, X., Long, D., Hashida, Y., and Bilskie, M. V.: Comparing Engineering- and Claims-Based Valuations of Salt Marsh Flood Protection: Evidence from Chatham County, Georgia, Natural Hazards and Earth System Sciences, 2026.

Contact: Xinyu Zeng (xyzeng@iastate.edu)

## Folder structure

```
00_MASTER.R          runs the R scripts in order
R/                   R scripts (data cleaning, estimation, benefits, tables, figures)
python/              maps (Figures 6, 10, 11, B1, B2)
data/                input data (see below)
output/              tables and figures are written here
```

Set `path` at the top of `00_MASTER.R` to the location of this folder, then run it. Each script can also be run alone after setting `path`.

## Scripts and results

| Script | Paper output | Saved to `output/` |
|---|---|---|
| `R/01_coastal_counties.R` | East Coast coastal counties used to select claims | `data/Geographic_Data/us_counties/coastal_counties.RData` |
| `R/02_data_clean.R` | NFIP claims cleaning, Table 2 | `Table2_summary_statistics.csv` |
| `R/03_census_tract.R` | Tract race (2020 Census) and poverty (2016–2020 ACS) | `data/Geographic_Data/census/` |
| `R/04_model_train.R` | Table 3 (fractional logit, marginal effects) | `model_results_meters_robust.html`, `marginal_effects_meters.html` |
| `R/05_model_validation.R` | Table 3 QAIC, out-of-sample R², RMSE, MAE | `Table3_fit_statistics.csv` |
| `R/06_model_simulation.R` | Tables 4 and A2 | `Table4_TableA2_benefits.csv`; house-level results in `data/simulation/Chatham_east_map.xlsx` |
| `R/07_usace_combine.R` | USACE damage results | `data/usace_result/Chatham_usace_damage.csv` (provided) |
| `R/08_socioeconomic_tables.R` | Tables 5 and 6; numbers in Sects. 3.3 and 3.5 | `Table5_Table6_benefits_by_quartile.csv`, `Section3_3_3_5_statistics.csv` |
| `R/09_figures.R` | Figures 5, 8, 9, C1 | `fig05_*.png`, `fig08_*.png`, `fig09_*.png`, `figC1_*.png` |
| `R/10_robustness.R` | Tables D1, D2, D3 | `beta_regression_results_meter.docx`, `TableD2_out_of_sample.csv`, `TableD3_fixed_effects.csv` |
| `R/11_sensitivity.R` | Table D4, percent reduction relative to no-marsh damage | `sensitivity_table.xlsx` |
| `R/12_other_stats.R` | Sample sizes, Sect. 3.1 water-level statistics | `sample_funnel.csv`, `Section3_1_water_levels.csv` |
| `python/fig06_parcel_nsi.py` | Figure 6 | |
| `python/fig10a_benefit_nfip.py`, `fig10b_benefit_usace.py`, `fig10c_benefit_diff.py` | Figure 10 (a)–(c) | |
| `python/fig11a_race_nfip.py`, `fig11b_poverty_nfip.py` | Figure 11 | |
| `python/figB1a_race_usace.py`, `figB1b_poverty_usace.py` | Figure B1 | |
| `python/figB2_race_house_value.py` | Figure B2 | |

Each R script prints its tables to the console and prints a line for each file it saves. Table 4 reports the USACE totals (40,964.6 and 26,587.9) truncated to $1,000.

Figures 1–4 and 7 (flow chart, model mesh, validation, Manning's n, simulated water-level change) are not produced by this code.

## Data

| File in `data/` | Source | Provided |
|---|---|---|
| `FEMA_Open_claim/FimaNfipClaims.csv` | FEMA OpenFEMA, FIMA NFIP Redacted Claims v2, https://www.fema.gov/openfema-data-page/fima-nfip-redacted-claims-v2 (downloaded 4 September 2024) | No (about 1 GB; download from FEMA and place it in `data/FEMA_Open_claim/`). Needed only for `02_data_clean.R`, `11_sensitivity.R`, Figure C1 and the sample funnel in `12_other_stats.R`; the master script runs without it. The dataset is updated regularly, so a new download can give slightly different samples. |
| `claim_subset/east_coast_claims_county.csv.gz`, `east_coast_claims_all.csv.gz` | Cleaned claims from `02_data_clean.R` | Yes |
| `Geographic_Data/us_counties/` | U.S. Census Bureau cartographic boundaries (2022); `coastal_counties.RData` from `01_coastal_counties.R` | Yes |
| `Geographic_Data/census/race.*`, `poverty.*` | 2020 Decennial Census (P2) and 2016–2020 ACS (B17001), from `03_census_tract.R` | Yes |
| `Geographic_Data/chatham/` | Chatham County boundary | Yes |
| `Chatham_county/Chatham.xlsx` | Parcel values (Chatham County–Savannah Area GIS, 2019), USACE National Structure Inventory (2022), and simulated flood depth at each house for Storms 0157 and 1313 (ADCIRC+SWAN, M. V. Bilskie), joined in ArcGIS Pro. Owner names, mailing addresses and legal descriptions are removed; only the fields used in the analysis are kept. | Yes |
| `usace_result/` | USACE depth-damage curves (`depth_dmg_fnl.csv`) and USACE damage for each house, with owner and address fields removed | Yes |
| `Geographic_Data/storm/` | Simulated maximum water depth rasters (ADCIRC+SWAN) | No, available from the corresponding author on request. Needed for Figure 10 and Sect. 3.1 statistics. |
| `maps/parcel/Parcel_Digest_2019.*` | Parcel Digest 2019, Chatham County–Savannah Area GIS open data (see `data_source.txt`); parcel outlines only, attributes removed | Yes. Used for Figure 6. |
| `maps/NSI/nsi_2022_13.gpkg` | USACE National Structure Inventory 2022, Georgia GeoPackage, https://www.hec.usace.army.mil/confluence/nsi | No (about 1.1 GB). Download and place it here to run Figure 6. |

`simulation/Chatham_east_map.xlsx` is created by `06_model_simulation.R`.

## Software

R 4.3 or later with dplyr, tidyr, readxl, writexl, openxlsx, psych, stargazer, sandwich, lmtest, margins, caret, fixest, betareg (3.2 or later, for the extended beta model), modelsummary, flextable, sf, terra, tidycensus, rnaturalearth, ggplot2 (3.5 or later), scales.

Run each map script from the `python/` folder (for example `python fig11a_race_nfip.py`); figures are saved to `output/`. Figure 6 needs the NSI GeoPackage and Figure 10 needs the water depth rasters, which are not included (see the data table). Python 3.10 or later with numpy, pandas, geopandas, matplotlib, matplotlib-scalebar, contextily, xyzservices, rasterio, shapely, pyproj (see `python/requirements.txt`).

Keys (not included):
- `03_census_tract.R` needs a free Census API key (https://api.census.gov/data/key_signup.html).
- All maps (Figures 6, 10, 11, B1, B2) use CARTO basemap tiles, which need a free key since September 2026 (https://carto.com/basemaps/apikey). Set the environment variable `CARTO_KEY` before running.

## Notes

- Water depth in the NFIP claims is in feet; the models used for the benefit calculation are estimated in feet and Table 3 reports the same models in meters.
- The bootstrap in `11_sensitivity.R` (500 draws) and the beta regressions take a long time on about 200,000 claims.
