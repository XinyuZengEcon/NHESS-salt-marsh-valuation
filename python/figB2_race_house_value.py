# -*- coding: utf-8 -*-
"""
Created on Mon Oct 13 22:42:33 2025

@author: Xinyu Zeng
"""

# race and property value 


import os
import numpy as np
import pandas as pd
import geopandas as gpd
import matplotlib.pyplot as plt
import contextily as ctx

from shapely.geometry import box
from matplotlib.lines import Line2D
from matplotlib.patches import Rectangle, FancyArrow
from mpl_toolkits.axes_grid1.inset_locator import inset_axes
from matplotlib.offsetbox import AnchoredOffsetbox, TextArea, VPacker, DrawingArea
from matplotlib_scalebar.scalebar import ScaleBar
import matplotlib.patches as mpatches
import matplotlib as mpl

import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from benefit_bins import POSITRON   #CARTO basemap with the CARTO_KEY, same as Figure 10

# ------------------ Global font setup ------------------
mpl.rcParams["font.family"] = "Times New Roman"
mpl.rcParams["axes.labelsize"] = 14
mpl.rcParams["axes.labelweight"] = "bold"
mpl.rcParams["xtick.labelsize"] = 12
mpl.rcParams["ytick.labelsize"] = 12
mpl.rcParams["axes.titlesize"] = 16
mpl.rcParams["axes.titleweight"] = "bold"
# ------------------ paths & ids ------------------
base_path  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
excel_path   = os.path.join(base_path, "simulation/Chatham_east_map.xlsx")
bnd_path   = os.path.join(base_path, "Geographic_Data/chatham/Chatham Boundary.shp")
race_path  = os.path.join(base_path, "Geographic_Data/census/race.shp")

# output
base_out   = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output")
out_dir    = os.path.join(base_out, f"other")
os.makedirs(out_dir, exist_ok=True)
out_path   = os.path.join(out_dir, f"race_house.png")

# ------------------ load data ------------------
df = pd.read_excel(excel_path)

chatham_gdf = gpd.GeoDataFrame(df, geometry=gpd.points_from_xy(df['x'], df['y']), crs="EPSG:4326")
boundary    = gpd.read_file(bnd_path)   # polygons
race_gdf    = gpd.read_file(race_path)  # polygons

# ------------------ race column ------------------
race_col = "Wht_prc"   # % of Black population
race_gdf[race_col] = pd.to_numeric(race_gdf[race_col], errors="coerce")

# scale if 0–1 instead of 0–100
if race_gdf[race_col].max() <= 1.2:
    race_gdf[race_col] *= 100

# ------------------ project to Web Mercator ------------------
target_crs = "EPSG:3857"
boundary_merc = boundary.to_crs(target_crs)
race_merc     = race_gdf.to_crs(target_crs)
points_merc   = chatham_gdf.to_crs(target_crs)

# map bounds
pt_minx, pt_miny, pt_maxx, pt_maxy = points_merc.total_bounds
co_minx, co_miny, co_maxx, co_maxy = boundary_merc.total_bounds
xmin = min(pt_minx, co_minx); ymin = min(pt_miny, co_miny)
xmax = max(pt_maxx, co_maxx); ymax = max(pt_maxy, co_maxy)
xpad = (xmax - xmin) * 0.05; ypad = (ymax - ymin) * 0.05
bounds = [xmin, ymin, xmax, ymax]

# ------------------ figure ------------------
fig = plt.figure(figsize=(15, 12))
fig.set_constrained_layout(True)
ax = fig.add_subplot(1, 1, 1)
# make more space on the right and top inside the axes for the legend
ax.set_xlim(xmin - xpad, xmax + xpad * 0.9)   
ax.set_ylim(ymin - ypad, ymax + ypad * 3.2)   


# basemap
ctx.add_basemap(ax, source=POSITRON, zoom=12, alpha=1)


# ------------------ property value (REAL_ESTAT) ------------------
prop_raw = pd.to_numeric(points_merc["REAL_ESTAT"], errors="coerce")

# Scale to $1000 if in full dollars
if np.nanmax(np.abs(prop_raw)) > 2000:
    prop_thou = prop_raw / 1000.0
else:
    prop_thou = prop_raw.copy()

# Compute observed min/max
min_val = np.nanmin(prop_thou)
max_val = np.nanmax(prop_thou)

# Define bins dynamically (replace ±inf with observed min/max)
prop_bins = [min_val, 200, 150, 300, 600, max_val]
prop_bins = sorted(prop_bins)

# Create labels
prop_labels = [f"{int(prop_bins[i])} – {int(prop_bins[i+1])}" for i in range(len(prop_bins)-1)]

# Bin property value
points_merc["_prop_bin"] = pd.cut(prop_thou, bins=prop_bins, labels=prop_labels, include_lowest=True)

# ------------------ color ramp for REAL_ESTAT (orange → red) ------------------
prop_colors = {
    prop_labels[0]: "#feedde",  # lightest
    prop_labels[1]: "#fdd0a2",
    prop_labels[2]: "#fdae6b",
    prop_labels[3]: "#fd8d3c",
    prop_labels[4]: "#d7301f",  # darkest red
}

# Plot property value points (on top of race polygons)
# Drop missing or invalid bins before plotting
valid_points = points_merc.dropna(subset=["_prop_bin"]).copy()

for lab in prop_labels:
    sel = (valid_points["_prop_bin"] == lab)
    if sel.any() and lab in prop_colors:
        valid_points.loc[sel].plot(
            ax=ax,
            color=prop_colors[lab],
            markersize=22,
            label=lab,
            alpha=0.9,
            zorder=3
        )

# ------------------ % White Population (choropleth) ------------------
race_col = "Wht_prc"
race_gdf[race_col] = pd.to_numeric(race_gdf[race_col], errors="coerce")
if race_gdf[race_col].max() <= 1.2:
    race_gdf[race_col] *= 100

race_bins   = [0, 10, 30, 50, 70, 100]
race_labels = [f"{race_bins[i]} – {race_bins[i+1]}%" for i in range(len(race_bins)-1)]
race_colors = ["#f7fcf5", "#c7e9c0", "#74c476", "#31a354", "#006d2c"]  # light → dark green

race_merc["_race_bin"] = pd.cut(race_merc[race_col], bins=race_bins, labels=race_labels, include_lowest=True)
race_color_map = dict(zip(race_labels, race_colors))

# Drop polygons that have no race bin assigned (e.g., NaN or outside 0–100)
race_valid = race_merc.dropna(subset=["_race_bin"]).copy()

# Map color safely
race_valid["color"] = race_valid["_race_bin"].map(race_color_map)

# Only keep valid colors (avoid NaN)
race_valid = race_valid[race_valid["color"].notna()]

# Plot race polygons
race_valid.plot(
    ax=ax,
    color=race_valid["color"],
    edgecolor="white",
    linewidth=0.5,
    alpha=0.85,
    zorder=1
)

boundary_merc.boundary.plot(ax=ax, edgecolor='black', linewidth=2.2, zorder=2)

# ------------------ build combined legend ------------------

import matplotlib.patches as mpatches
from matplotlib.lines import Line2D

race_patches = [
    mpatches.Patch(facecolor=color, edgecolor="white", label=lab)
    for lab, color in zip(race_labels, race_colors)
]

prop_legend_handles = [
    Line2D([0], [0], marker='o', color='w', label=f"{lab} ($1000)",
           markerfacecolor=prop_colors[lab], markersize=8)
    for lab in prop_labels
]

boundary_handle = Line2D([0], [0], color='black', lw=2, label='Chatham Boundary')

dummy_prop = mpatches.Patch(color='none', label="House Property Value ($1000)")
dummy_race = mpatches.Patch(color='none', label="% White Population")

combined_handles = [dummy_prop] + prop_legend_handles + [dummy_race] + race_patches + [boundary_handle]

leg = ax.legend(
    handles=combined_handles,
    fontsize=18,
    loc='upper right',
    bbox_to_anchor=(0.9999, 0.9999),
    borderaxespad=0.25,
    frameon=True,
    framealpha=0.95,
    handlelength=1.2,
    labelspacing=0.4,
)

for txt in leg.get_texts():
    txt.set_fontsize(18)
    txt.set_fontfamily("Times New Roman")
    # make section headers bold
    if txt.get_text() in ["House Property Value ($1000)", "% White Population"]:
        txt.set_weight("bold")

leg.get_title().set_fontsize(13)
leg.get_title().set_weight("bold")
leg.get_title().set_fontfamily("Times New Roman")


# ------------------ inset map ------------------
se_geo = gpd.GeoSeries([box(-83.5, 30.5, -79.5, 34.5)], crs="EPSG:4326").to_crs(target_crs)
se_bounds = se_geo.total_bounds
inset_ax = inset_axes(ax, width="40%", height="40%", loc='lower left',
                      bbox_to_anchor=(0.02, 0.02, 0.5, 0.5), bbox_transform=ax.transAxes)
inset_ax.set_xlim(se_bounds[0], se_bounds[2])
inset_ax.set_ylim(se_bounds[1], se_bounds[3])
ctx.add_basemap(inset_ax, source=POSITRON, zoom=6, alpha=1, attribution=False)
cx, cy = (bounds[0]+bounds[2])/2, (bounds[1]+bounds[3])/2
study_size = (se_bounds[2]-se_bounds[0]) * 0.2
study_rect = Rectangle((cx - study_size/2, cy - study_size/2),
                       study_size, study_size, facecolor='none', edgecolor='red', linewidth=1, zorder=15)
inset_ax.add_patch(study_rect)
inset_ax.set_xticks([]); inset_ax.set_yticks([])
for spine in inset_ax.spines.values():
    spine.set_edgecolor('black'); spine.set_linewidth(2)

ax.set_axis_off()

# ------------------ save ------------------
plt.savefig(out_path, dpi=300, bbox_inches="tight")
plt.show()
print(f"Saved: {out_path}")
