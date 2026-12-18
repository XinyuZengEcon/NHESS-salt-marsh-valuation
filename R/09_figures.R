####################################################
###                 Figures                      ###
####################################################
#Figure 5: USACE depth-damage functions
#Figure 8: NFIP-derived function compared with the USACE curves
#Figure 9: predicted marsh benefits across water-depth bins, storm 0157
#Figure C1: recorded NFIP flood depths (depth unit check)
#input:  usace_result/depth_dmg_fnl.csv, usace_result/df_Marsh_0157.RData, usace_result/df_noMarsh_0157.RData,
#        claim_subset/east_coast_claims_county.csv.gz, simulation/Chatham_east_map.xlsx,
#        FEMA_Open_claim/FimaNfipClaims.csv (Figure C1 only, not provided, see README)

#path is set in 00_MASTER.R; to run this script alone, set it here
#path <- "C:/files/NHESS_code"
setwd(file.path(path, "data"))
output_path <- file.path(path, "output/")

options(scipen = 999)          # no scientific notation

packages <- c("dplyr","ggplot2","scales","openxlsx")
lapply(packages, require, character.only = TRUE)

# Register common Windows fonts for R's graphics devices
if (.Platform$OS.type == "windows") {
  windowsFonts(`Times New Roman` = windowsFont("Times New Roman"))
}


###############################################
## Figure 5. USACE depth-damage function
###############################################

df <- read.csv("usace_result/depth_dmg_fnl.csv", fileEncoding = "UTF-8-BOM") %>%
  filter(type == "structure") %>%
  mutate(water_m    = Water.Height.ft * 0.3048,  # convert to meters
         stories_f  = factor(stories_num, levels = c(1, 2, 3),
                             labels = c("One-Story", "Two-Story", "Three-Story")),
         basement_f = factor(basement, levels = c(0, 1),
                             labels = c("No Basement", "With Basement")))

fig5 <- ggplot(df, aes(x = water_m, y = pct_dmg_to_val,
                       color = stories_f, linetype = basement_f,
                       group = interaction(stories_f, basement_f))) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 1.8, stroke = 0.5) +
  scale_color_manual(values = c("#0072B2", "#009E73", "#E69F00"), name = "Stories") +
  scale_linetype_manual(values = c("solid", "twodash"), name = "Basement") +
  scale_x_continuous(name = "Water Depth (meters)", breaks = pretty_breaks(n = 8)) +
  scale_y_continuous(name = "Relative Damage (%)",
                     limits = c(0, 50), breaks = seq(0, 50, 10)) +
  theme_minimal() +
  theme(
    text = element_text(family = "Times New Roman", size = 12),
    axis.title = element_text(size = 14, face = "bold"),
    axis.text  = element_text(size = 12),
    legend.title = element_text(size = 13, face = "bold"),
    legend.text  = element_text(size = 12),
    legend.position = "inside",
    legend.position.inside = c(0.03, 0.97),
    legend.justification.inside = c(0, 1),
    legend.background = element_rect(fill = "white", color = NA),
    panel.background = element_rect(fill = "white", color = NA),
    plot.background  = element_rect(fill = "white", color = NA),
    panel.grid.major = element_line(color = "grey85", linewidth = 0.4),
    panel.grid.minor = element_line(color = "grey92", linewidth = 0.25)
  )

fig5
ggsave(paste0(output_path, "fig05_usace_depth_damage.png"),
       plot = fig5, width = 7.5, height = 4.5, dpi = 300, bg = "white")



###############################################
## Figure 8. NFIP claims, NFIP-derived function and USACE curves
###############################################
#grey boxplots: relative damage of NFIP claims per 1-ft depth bin (meter axis)
#blue: NFIP-derived fitted function with interactions (mean, band = range across the 6 building types)
#red: USACE curves (mean, band = range across building types)

claims <- read.csv("claim_subset/east_coast_claims_county.csv.gz") %>%
  rename(Floor = numberOfFloorsInTheInsuredBuilding,
         Basement_crawl = Basement_Crawl) %>%
  mutate(water_m = waterDepth * 0.3048)

# Bin edges in meters corresponding to 1-ft steps
min_ft   <- floor(min(claims$waterDepth, na.rm = TRUE))
max_ft   <- ceiling(max(claims$waterDepth, na.rm = TRUE))
breaks_m <- seq(min_ft * 0.3048, max_ft * 0.3048, by = 0.3048)
bin_w    <- diff(breaks_m)[1]
mids     <- head(breaks_m, -1) + bin_w / 2

box_df <- claims %>%
  mutate(bin   = cut(water_m, breaks = breaks_m, include.lowest = TRUE, right = FALSE),
         x_mid = mids[as.integer(bin)]) %>%
  filter(!is.na(bin), is.finite(relative_damage))

#NFIP fitted curve (fractional logit with interactions, column 4 of Table 3)
fit <- glm(proportion ~ water_m * Floor * Basement_crawl,
           data = claims, family = quasibinomial())

grid_nfip <- expand.grid(water_m = seq(0, max(mids), by = 0.05),
                         Floor = c(1, 2, 3), Basement_crawl = c(0, 1))
grid_nfip$pred <- predict(fit, grid_nfip, type = "response") * 100

nfip_band <- grid_nfip %>%
  group_by(water_m) %>%
  summarise(lo = min(pred), hi = max(pred), mid = mean(pred), .groups = "drop") %>%
  mutate(source = "NFIP-derived")

#USACE curves (same file as Figure 5)
usace_band <- read.csv("usace_result/depth_dmg_fnl.csv", fileEncoding = "UTF-8-BOM") %>%
  filter(type == "structure") %>%
  mutate(water_m = Water.Height.ft * 0.3048) %>%
  filter(water_m >= 0) %>%
  group_by(water_m) %>%
  summarise(lo = min(pct_dmg_to_val), hi = max(pct_dmg_to_val),
            mid = mean(pct_dmg_to_val), .groups = "drop") %>%
  mutate(source = "USACE")

bands <- bind_rows(nfip_band, usace_band)

fig8 <- ggplot() +
  geom_boxplot(data = box_df,
               aes(x = x_mid, y = relative_damage, group = bin, fill = "NFIP claims"),
               color = "grey45", outlier.shape = NA, width = bin_w * 0.7) +
  geom_ribbon(data = bands,
              aes(x = water_m, ymin = lo, ymax = hi, fill = source),
              alpha = 0.22, show.legend = FALSE) +
  geom_line(data = bands,
            aes(x = water_m, y = mid, color = source, linetype = source),
            linewidth = 1.2) +
  scale_fill_manual(values = c("NFIP claims" = "grey85", "NFIP-derived" = "#2166ac", "USACE" = "#b2182b"),
                    breaks = "NFIP claims", name = NULL) +
  scale_color_manual(values = c("NFIP-derived" = "#2166ac", "USACE" = "#b2182b"), name = NULL) +
  scale_linetype_manual(values = c("NFIP-derived" = "solid", "USACE" = "twodash"), name = NULL) +
  guides(fill = guide_legend(order = 1)) +
  scale_x_continuous(name = "Water Depth (meters)",
                     limits = c(0, max(mids) + bin_w / 2),
                     breaks = seq(0, ceiling(max(mids)), 0.5)) +
  scale_y_continuous(name = "Relative Damage (%)",
                     limits = c(0, 100), breaks = seq(0, 100, 20)) +
  theme_minimal() +
  theme(
    text = element_text(family = "Times New Roman", size = 12),
    axis.title = element_text(size = 14, face = "bold"),
    axis.text  = element_text(size = 12),
    legend.text = element_text(size = 11),
    legend.position = "inside",
    legend.position.inside = c(0.98, 0.98),
    legend.justification.inside = c(1, 1),
    legend.spacing.y = unit(0, "pt"),
    panel.grid.minor = element_blank(),
    panel.grid.major = element_line(color = "grey88", linewidth = 0.3)
  )

fig8
ggsave(paste0(output_path, "fig08_nfip_usace_curves.png"),
       plot = fig8, width = 8, height = 5, dpi = 300, bg = "white")



###############################################
## Figure 9. marsh benefits across water-depth bins
###############################################

#USACE benefits
load("usace_result/df_Marsh_0157.RData")
load("usace_result/df_noMarsh_0157.RData")
usace <- left_join(df_noMarsh_0157, df_Marsh_0157, "fd_id") %>%
  mutate(benefit_k = damage.noMarsh_0157 - damage.Marsh_0157,
         water_m   = Water.Height.ft.Marsh_0157.x * 0.3048,
         source    = "USACE") %>%
  select(water_m, benefit_k, source)

#NFIP benefits: depth above the first floor, rounded to the nearest foot as in the USACE result
nfip <- read.xlsx("simulation/Chatham_east_map.xlsx") %>%
  mutate(water_m  = round(depth_Storm_0157_f2) * 0.3048,
         benefit_k = damage0157_difference_3,
         source   = "NFIP-derived") %>%
  select(water_m, benefit_k, source)

# same 1-ft bins for both series, shown in meters
binned <- bind_rows(usace, nfip) %>%
  filter(!is.na(water_m), !is.na(benefit_k), water_m >= 0, water_m <= 3.1) %>%   # 0-10 ft
  group_by(source, water_m) %>%
  summarise(benefit_k = sum(benefit_k), .groups = "drop")

fig9 <- ggplot(binned, aes(x = water_m, y = benefit_k, fill = source)) +
  geom_col(position = position_dodge(width = 0.25), width = 0.24) +
  scale_fill_manual(values = c("USACE" = "#b2182b", "NFIP-derived" = "#2166ac"),
                    name = NULL) +
  scale_x_continuous(name = "Water Depth (meters)", breaks = seq(0, 3, by = 0.5)) +
  scale_y_continuous(name = "Predicted Net Benefits ($1,000)",
                     labels = comma) +
  theme_minimal() +
  theme(
    text = element_text(family = "Times New Roman", size = 12),
    axis.title = element_text(size = 14, face = "bold"),
    legend.position = "inside",
    legend.position.inside = c(0.98, 0.98),
    legend.justification.inside = c(1, 1),
    panel.grid.major.x = element_blank(),
    panel.grid.minor = element_blank(),
    panel.background = element_blank()
  )

fig9
ggsave(paste0(output_path, "fig09_benefit_depth_bins.png"),
       plot = fig9, width = 8, height = 4.5, dpi = 300, bg = "white")



###############################################
## Figure C1. recorded NFIP flood depths
###############################################
#needs the raw OpenFEMA file; skipped if it is not in data/FEMA_Open_claim
if (file.exists("FEMA_Open_claim/FimaNfipClaims.csv")) {

  # Raw single-family claims BEFORE the 8-ft depth cap
  raw <- read.csv("FEMA_Open_claim/FimaNfipClaims.csv")

  sf_claims <- raw %>%
    filter(occupancyType == 1) %>%                     # single-family
    mutate(rel = buildingDamageAmount / buildingPropertyValue) %>%
    filter(!is.na(waterDepth), is.finite(rel), rel > 0, rel <= 1) %>%
    mutate(mult12 = waterDepth > 0 & waterDepth %% 12 == 0)

  # Share of anomalous records at positive multiples of 12 among positive-depth records (about 5%, Sect. 2.4)
  print(mean(sf_claims$mult12[sf_claims$waterDepth > 0]) * 100)
  # share of single-family claims removed by the 8-ft cap (about 12%, Sect. 2.4)
  print(mean(sf_claims$waterDepth > 8) * 100)

  figC1 <- ggplot(sf_claims %>% filter(waterDepth > -2, waterDepth <= 40),
                  aes(x = waterDepth, fill = mult12)) +
    geom_histogram(binwidth = 1, color = "white", boundary = 0) +
    geom_vline(xintercept = 8, linetype = "dashed", linewidth = 0.7) +
    annotate("text", x = 8.4, y = Inf, label = "8-ft cap",
             hjust = 0, vjust = 1.5, family = "Times New Roman", size = 4) +
    scale_fill_manual(values = c(`FALSE` = "grey60", `TRUE` = "#b2182b"),
                      labels = c("Other depths", "Multiple of 12 (anomaly)"),
                      name = NULL) +
    scale_y_continuous(labels = comma) +
    labs(x = "Recorded flood depth (feet)", y = "Number of claims") +
    theme_minimal() +
    theme(text = element_text(family = "Times New Roman", size = 12),
          axis.title = element_text(size = 14, face = "bold"),
          legend.position = "inside",
          legend.position.inside = c(0.75, 0.85),
          panel.grid.minor = element_blank())

  figC1
  ggsave(paste0(output_path, "figC1_depth_unit_check.png"), figC1,
         width = 7.5, height = 4.5, dpi = 300, bg = "white")
  print("Figure C1 saved to output/figC1_depth_unit_check.png")
} else {
  print("raw OpenFEMA claims file not in data/FEMA_Open_claim, Figure C1 skipped")
}


print("Figure 5 saved to output/fig05_usace_depth_damage.png")
print("Figure 8 saved to output/fig08_nfip_usace_curves.png")
print("Figure 9 saved to output/fig09_benefit_depth_bins.png")
