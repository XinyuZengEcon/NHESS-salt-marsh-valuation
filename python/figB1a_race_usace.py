# -*- coding: utf-8 -*-
"""
Created on Sun Aug 24 23:22:38 2025

@author: Xinyu Zeng
"""
# -*- coding: utf-8 -*-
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
storm_id   = "0157"  # change to "1313"
base_path  = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
csv_path   = os.path.join(base_path, "usace_result/Chatham_usace_damage.csv")
bnd_path   = os.path.join(base_path, "Geographic_Data/chatham/Chatham Boundary.shp")
race_path  = os.path.join(base_path, "Geographic_Data/census/race.shp")

# output
base_out   = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output")
out_dir    = os.path.join(base_out, f"storm{storm_id}")
os.makedirs(out_dir, exist_ok=True)
out_path   = os.path.join(out_dir, f"MarshBenefit_USACE_black_storm{storm_id}.png")

# ------------------ load data ------------------
df = pd.read_csv(csv_path)
no_marsh_col = f"damage.noMarsh_{storm_id}"
marsh_col    = f"damage.Marsh_{storm_id}"
benefit_col  = f"benefit_{storm_id}"
if benefit_col not in df.columns:
    df[benefit_col] = df[no_marsh_col] - df[marsh_col]

chatham_gdf = gpd.GeoDataFrame(df, geometry=gpd.points_from_xy(df['x'], df['y']), crs="EPSG:4326")
boundary    = gpd.read_file(bnd_path)   # polygons
race_gdf    = gpd.read_file(race_path)  # polygons

# ------------------ race column ------------------
race_col = "Blck_pr"   # % of Black population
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

# ------------------ race choropleth ------------------
race_bins   = [0, 10, 30, 50, 70, 100]
race_labels = [f"{race_bins[i]} - {race_bins[i+1]}%" for i in range(len(race_bins)-1)]
race_colors = ["#E5F4EA", "#CBE8D3", "#A6D6B7", "#7FC89B", "#47A87B"]  # soft green ramp

cat = pd.cut(race_merc[race_col], bins=race_bins, include_lowest=True, labels=race_labels)
race_merc["_race_bin"] = cat

color_map = dict(zip(race_labels, race_colors))
facecolors = race_merc["_race_bin"].map(color_map).astype(object).fillna("#dddddd")
race_merc.plot(ax=ax, color=facecolors, edgecolor="white", linewidth=0.5, alpha=0.85)

# legend patches
race_patches = [mpatches.Patch(facecolor=color_map[l], edgecolor="white", label=l) for l in race_labels]

# boundary
boundary_merc.boundary.plot(ax=ax, edgecolor='black', linewidth=2.5)

# ------------------ benefit points (binned like the figure, in $1000) ------------------
benef_raw = points_merc[benefit_col].astype(float)

# If values look like dollars (not $1000), scale to thousands for binning
benef_thou = benef_raw.copy()
if np.nanmax(np.abs(benef_raw)) > 200:   # heuristic: likely in dollars
    benef_thou = benef_raw / 1000.0

# Define bins and labels
# Compute actual min and max
benef_min = float(np.nanmin(benef_thou))
benef_max = float(np.nanmax(benef_thou))

# Define bins: keep 0, 4, 8, 16 as internal cut points, but replace
# the extremes with the true min/max from the data
benef_bins = [benef_min, 0, 4, 8, 16, benef_max]

# Ensure bins are strictly increasing (avoid ValueError if max < 16)
benef_bins = sorted(set(benef_bins))  # remove duplicates and sort
if len(benef_bins) < 2:
    raise ValueError("Not enough variation in data to create bins.")

# Build labels based on those bins
benef_labels = []
for i in range(len(benef_bins) - 1):
    lo, hi = benef_bins[i], benef_bins[i + 1]
    # format nicely: integers if clean, one decimal otherwise
    lo_s = f"{int(round(lo))}" if abs(lo - round(lo)) < 1e-6 else f"{lo:.1f}"
    hi_s = f"{int(round(hi))}" if abs(hi - round(hi)) < 1e-6 else f"{hi:.1f}"
    benef_labels.append(f"{lo_s}–{hi_s}")

# Assign categories
mask_valid = benef_thou.notna()
cat = pd.cut(benef_thou[mask_valid],
              bins=benef_bins,
              labels=benef_labels,
              include_lowest=True,
              right=True)

# ------------------ Colors and plotting ------------------
# Color ramp: navy for ≤0, then orange ramp for positive ranges
palette =  ["#b2182b", "#d1e5f0", "#92c5de", "#4393c3", "#2166ac"]
#["#1f4e79", "#fee8c8", "#fdbb84", "#fc8d59", "#d7301f"]
benef_colors = dict(zip(benef_labels, palette[:len(benef_labels)]))

# Plot each bin as its own layer (build legend entries)
benef_legend_handles = []
for lab in benef_labels:
    sel = (cat == lab)
    if sel.any():
        pts = points_merc.loc[benef_thou.index[mask_valid][sel]]
        pts.plot(ax=ax, color=benef_colors[lab], markersize=20, label=lab)
        benef_legend_handles.append(
            Line2D([0], [0], marker='o', color='w', label=lab,
                   markerfacecolor=benef_colors[lab], markersize=8)
        )


# ------------------ build two legends ------------------

import matplotlib.patches as mpatches
from matplotlib.lines import Line2D

# race legend patches
race_patches = [mpatches.Patch(facecolor=color_map[l], edgecolor="white", label=l) for l in race_labels]

# marsh benefit legend handles
benef_legend_handles = []
for lab in benef_labels:
    benef_legend_handles.append(
        Line2D([0], [0], marker='o', color='w', label=f"{lab}",
               markerfacecolor=benef_colors[lab], markersize=8)
    )

# boundary line handle
boundary_handle = Line2D([0], [0], color='black', lw=2, label='Chatham Boundary')

# dummy headers (no marker shown)
dummy_marsh = mpatches.Patch(color='none', label="Marsh Benefit (USACE, $1000)")
dummy_race  = mpatches.Patch(color='none', label="% Black Population")

combined_handles = [dummy_marsh] + benef_legend_handles + [dummy_race] + race_patches + [boundary_handle]

fig.subplots_adjust(right=0.85)   # leave a margin

# keep legend anchored near the corner but slightly inset
# --- make the legend overlay *more* on the map ---
leg = ax.legend(
    handles=combined_handles,
    fontsize=18,
    loc='upper right',
    bbox_to_anchor=(0.9999, 0.9999),   # near the UR corner; increase to (0.995, 0.995) if needed
    borderaxespad=0.25,
    frameon=True,
    framealpha=0.95,
    handlelength=1.2,
    labelspacing=0.4,
)



# Legend text
for txt in leg.get_texts():
    txt.set_fontsize(18)
    txt.set_fontfamily("Times New Roman")
    # make dummy section headers bold
    if txt.get_text() in ["Marsh Benefit (USACE, $1000)", "% Black Population"]:
        txt.set_weight("bold")

# Legend title (if you set one explicitly)
leg.get_title().set_fontsize(13)
leg.get_title().set_weight("bold")
leg.get_title().set_fontfamily("Times New Roman")

# ------------------ north arrow & scalebar ------------------
arrow_area = DrawingArea(40, 80, 0, 0)
arrow = FancyArrow(20, 10, 0, 50, width=6, head_width=20, head_length=20, color='black')
arrow_area.add_artist(arrow)
north_label = TextArea("N", textprops=dict(color='black', size=16, weight='bold'))
north_arrow = VPacker(children=[north_label, arrow_area], align="center", pad=0, sep=2)
anchor = AnchoredOffsetbox(loc='upper left', child=north_arrow, pad=0.4, frameon=False, borderpad=1.0)
ax.add_artist(anchor)

scalebar = ScaleBar(dx=1, units='m', dimension='si-length',
                    length_fraction=0.2, location='lower right',
                    scale_loc='bottom', box_alpha=1, color='black',
                    border_pad=0.5, pad=0.4, font_properties={'weight': 'bold', 'size': 10})
ax.add_artist(scalebar)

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
