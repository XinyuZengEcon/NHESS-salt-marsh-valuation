####################################################
###         Combine USACE damage results         ###
####################################################
#USACE depth-damage calculation: damage of each house with and without marsh
#input:  usace_result/df_Marsh_XXXX.RData, usace_result/df_noMarsh_XXXX.RData, Chatham_county/Chatham_new_map.csv
#output: usace_result/Chatham_usace_damage.csv (provided in data/; used for the USACE column of Tables 4-6 and the maps)
#note: 11_sensitivity.R recomputes the USACE benefit from depth_dmg_fnl.csv as a check (41.0 million)

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data", "usace_result"))

library(dplyr)

load("df_Marsh_0157.RData")
load("df_Marsh_1313.RData")
load("df_noMarsh_0157.RData")
load("df_noMarsh_1313.RData")

dat <- read.csv("../Chatham_county/Chatham_new_map.csv")

df <- dat %>% select(FID, fd_id, occtype ,found_ht,x, y,Basement, num_story,REAL_ESTAT,LAND_VALUE)

Marsh_0157 <- df_Marsh_0157 %>%
  select(fd_id, damage.Marsh_0157)

Marsh_1313 <- df_Marsh_1313 %>%
  select(fd_id,  damage.Marsh_1313)

noMarsh_0157 <- df_noMarsh_0157 %>%
  select(fd_id,  damage.noMarsh_0157)

noMarsh_1313 <- df_noMarsh_1313 %>%
  select(fd_id,  damage.noMarsh_1313)


# Merge the data frames by fd_id
combined_df <- left_join(df, Marsh_0157, by = "fd_id") %>%
  left_join(Marsh_1313, by = "fd_id") %>%
  left_join(noMarsh_0157, by = "fd_id") %>%
  left_join(noMarsh_1313, by = "fd_id")


write.csv(combined_df, "Chatham_usace_damage.csv", na = "")


#take the difference of the two histogram for the same storm
#Benefit of Marsh=(Damage without Marsh)−(Damage with Marsh), in $1000
Chatham_differences <- combined_df %>%
  mutate(damage0157_difference = ( damage.noMarsh_0157-damage.Marsh_0157) ,
         damage1313_difference = (damage.noMarsh_1313-damage.Marsh_1313)) %>%
  select(damage0157_difference, damage1313_difference)

#Aggregate summary of storm damage reduction due to marsh (Table 4 and Table A2, USACE)
total_damage_reduction <- Chatham_differences %>%
  summarize(
    total_damage0157_reduction = sum(damage0157_difference, na.rm = TRUE), # Total reduction for storm 0157
    total_damage1313_reduction = sum(damage1313_difference, na.rm = TRUE)  # Total reduction for storm 1313
  )

# Calculate Average Damage Reduction due to Marsh
average_damage_reduction <- Chatham_differences %>%
  summarize(
    average_damage0157_reduction = mean(damage0157_difference, na.rm = TRUE), # Average reduction for storm 0157
    average_damage1313_reduction = mean(damage1313_difference, na.rm = TRUE)  # Average reduction for storm 1313
  )

print(total_damage_reduction)
print(average_damage_reduction)


print("USACE damage saved to data/usace_result/Chatham_usace_damage.csv")
