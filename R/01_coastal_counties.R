####################################################
###     Find the counties of US coastal line     ###
####################################################
#output: Geographic_Data/us_counties/coastal_counties.RData (provided in data/)

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data", "Geographic_Data"))

library(sf)
library(rnaturalearth)

# Read the shapefile for US counties (Census Bureau cartographic boundary, 2022)
us_counties <- st_read("us_counties/cb_2022_us_county_20m.shp")

# Download and load the coastline data (this is a generalized global coastline)
coastline <- ne_download(scale = 10, type = "coastline", category = "physical", returnclass = "sf")

# Define East Coast states
east_coast_states <- c("Maine", "New Hampshire", "Massachusetts", "Rhode Island",
                       "Connecticut", "New York", "New Jersey", "Delaware",
                       "Maryland", "Virginia", "North Carolina", "South Carolina",
                       "Georgia", "Florida")

# Filter counties for these states
east_coast_counties <- us_counties[us_counties$STATE_NAME %in% east_coast_states, ]


# Transform both datasets to the same CRS
east_coast_counties <- st_transform(east_coast_counties, st_crs(coastline))
coastline <- st_transform(coastline, st_crs(east_coast_counties))

# Identify counties that intersect with the coastline
coastal_counties_logical <- st_intersects(east_coast_counties, coastline, sparse = FALSE)

# Extract the counties that intersect
coastal_counties <- east_coast_counties[apply(coastal_counties_logical, 1, any), ]
save(coastal_counties, file = "us_counties/coastal_counties.RData")


# Plot the counties that border the coastline
plot(st_geometry(coastal_counties), col = 'blue', border = 'black', main = "Coastal Counties Bordering the East Coast of the US")
plot(st_geometry(coastline), col = 'red', add = TRUE)


print("coastal counties saved to data/Geographic_Data/us_counties/coastal_counties.RData")
