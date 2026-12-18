####################################################
###      Race and poverty by census tract        ###
####################################################
#output: Geographic_Data/census/race.shp, Geographic_Data/census/poverty.shp (provided in data/)
#tidycensus needs a free Census API key: https://api.census.gov/data/key_signup.html
#save it once with census_api_key("YOUR KEY", install = TRUE), or set CENSUS_API_KEY

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))

library(tidycensus)
library(dplyr)
library(tidyr)
library(sf)

#####################
# Race map
#####################

# Download the decennial census data for race
# P2: Hispanic or Latino, and not Hispanic or Latino by race (White alone, Black alone, ...)
race <- get_decennial(
  geography = "tract",
  state = "GA",
  county = "Chatham",
  variables = c(
    Hispanic = "P2_002N",
    White = "P2_005N",
    Black = "P2_006N",
    Native = "P2_007N",
    Asian = "P2_008N"
  ),
  summary_var = "P2_001N",  # Total population
  year = 2020,
  geometry = TRUE
) %>%
  mutate(percent = 100 * (value / summary_value))

# Reshape the data to wide format
wide_race <- pivot_wider(
  data = race,
  id_cols = c("GEOID", "NAME", "geometry", "summary_value"),
  names_from = "variable",
  values_from = "value"
)

# Summarize the race data by GEOID and calculate percentages
sum_race <- wide_race %>%
  group_by(GEOID) %>%
  summarise(
    GEOID = first(GEOID),
    NAME = first(NAME),
    geometry = first(geometry),
    summary_value = first(summary_value),
    Hispanic = sum(Hispanic, na.rm = TRUE),
    White = sum(White, na.rm = TRUE),
    Black = sum(Black, na.rm = TRUE),
    Native = sum(Native, na.rm = TRUE),
    Asian = sum(Asian, na.rm = TRUE)
  ) %>%
  mutate(
    Hispanic_percent = 100 * Hispanic / summary_value,
    White_percent = 100 * White / summary_value,
    Black_percent = 100 * Black / summary_value,
    Native_percent = 100 * Native / summary_value,
    Asian_percent = 100 * Asian / summary_value,
    bl_wh = Black / White  # Black to White ratio
  )

# Save the result to a shapefile (field names are shortened by the shapefile format, e.g. Blck_pr, Wht_prc)
st_write(sum_race, "Geographic_Data/census/race.shp", delete_dsn = TRUE)



#####################
# Poverty Map
#####################

chatham_tract_poverty <- get_acs(geography = "tract",
                                 variables =  c(total = "B17001_001E",
                                                below_poverty = "B17001_002E"), # Poverty Status in the Past 12 Months - Below Poverty Level
                                 year = 2020,
                                 state = "GA",
                                 county = "Chatham",
                                 survey = "acs5",   # 2016-2020 5-year ACS
                                 geometry = TRUE,
                                 output = "wide")%>%
  mutate(poverty= below_poverty/total* 100)

st_write(chatham_tract_poverty, "Geographic_Data/census/poverty.shp", delete_dsn = TRUE)


print("race and poverty saved to data/Geographic_Data/census/race.shp, poverty.shp")
