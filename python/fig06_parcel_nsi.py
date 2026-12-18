# -*- coding: utf-8 -*-
"""
Created on Mon Feb  2 23:45:53 2026

@author: Xinyu Zeng
Revised version with improved error handling and compatibility
"""

import geopandas as gpd
import matplotlib.pyplot as plt
import contextily as cx
from matplotlib.lines import Line2D
from matplotlib.patches import Patch
from matplotlib_scalebar.scalebar import ScaleBar
import os
import warnings

import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from benefit_bins import POSITRON   #CARTO basemap with the CARTO_KEY, same as Figure 10

# Suppress warnings for cleaner output
warnings.filterwarnings('ignore')

# ------------------------------------------------------------
# INPUT FILES 
# ------------------------------------------------------------
BASE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
PARCEL_SHP = os.path.join(BASE_PATH, "maps", "parcel", "Parcel_Digest_2019.shp")
BOUNDARY_SHP = os.path.join(BASE_PATH, "Geographic_Data", "chatham", "Chatham Boundary.shp")
NSI_GPKG = os.path.join(BASE_PATH, "maps", "NSI", "nsi_2022_13.gpkg")

OUT_PNG = os.path.join(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output"), "fig06_parcel_nsi.png")

# ------------------------------------------------------------
# LOAD DATA
# ------------------------------------------------------------
print("Loading data...")

try:
    parcels = gpd.read_file(PARCEL_SHP)
    print(f"✓ Loaded {len(parcels)} parcels")
except Exception as e:
    print(f"✗ Error loading parcels: {e}")
    raise

try:
    boundary = gpd.read_file(BOUNDARY_SHP)
    print(f"✓ Loaded boundary ({len(boundary)} features)")
except Exception as e:
    print(f"✗ Error loading boundary: {e}")
    raise

# Detect and load NSI layer
try:
    layers = gpd.list_layers(NSI_GPKG)
    layer_names = layers["name"].tolist()
    print(f"Available NSI layers: {layer_names}")
    
    preferred = ["buildings", "nsi_buildings", "structures", "points"]
    use_layer = next((l for l in preferred if l in layer_names), layer_names[0])
    
    nsi = gpd.read_file(NSI_GPKG, layer=use_layer)
    print(f"✓ Loaded NSI layer '{use_layer}' ({len(nsi)} features)")
    print(f"  Geometry types: {nsi.geom_type.value_counts().to_dict()}")
except Exception as e:
    print(f"✗ Error loading NSI: {e}")
    raise

# ------------------------------------------------------------
# GEOMETRY PROCESSING
# ------------------------------------------------------------
# Remove invalid geometries
print("\nCleaning geometries...")
nsi = nsi[nsi.is_valid].copy()
parcels = parcels[parcels.is_valid].copy()
boundary = boundary[boundary.is_valid].copy()

# Convert NSI polygons to points if needed
if nsi.geom_type.isin(["Polygon", "MultiPolygon"]).any():
    print("Converting polygon geometries to representative points...")
    nsi["geometry"] = nsi.geometry.representative_point()

# Handle empty geometries
nsi = nsi[~nsi.is_empty]
parcels = parcels[~parcels.is_empty]
boundary = boundary[~boundary.is_empty]

print(f"After cleaning: {len(nsi)} NSI points, {len(parcels)} parcels, {len(boundary)} boundary features")

# ------------------------------------------------------------
# CRS CHECK AND PROJECTION
# ------------------------------------------------------------
print("\nOriginal CRS:")
print(f"  Parcels:  {parcels.crs}")
print(f"  Boundary: {boundary.crs}")
print(f"  NSI:      {nsi.crs}")

# Project to Web Mercator (EPSG:3857)
print("\nProjecting to Web Mercator (EPSG:3857)...")
parcels = parcels.to_crs(epsg=3857)
boundary = boundary.to_crs(epsg=3857)
nsi = nsi.to_crs(epsg=3857)

# ------------------------------------------------------------
# SPATIAL FILTERING (Optional - uncomment to clip to boundary)
# ------------------------------------------------------------
# print("\nClipping data to boundary extent...")
# boundary_union = boundary.unary_union
# nsi = nsi[nsi.intersects(boundary_union.buffer(5000))]  # 5km buffer
# parcels = parcels[parcels.intersects(boundary_union.buffer(5000))]
# print(f"After clipping: {len(nsi)} NSI points, {len(parcels)} parcels")

# ------------------------------------------------------------
# PLOT
# ------------------------------------------------------------
print("\nCreating map...")
fig, ax = plt.subplots(figsize=(14, 10))

# Parcels (light pink)
parcels.plot(
    ax=ax,
    facecolor="#f3c7c7",
    edgecolor="none",
    alpha=0.55,
    zorder=2
)

# Chatham boundary (red)
boundary.plot(
    ax=ax,
    facecolor="none",
    edgecolor="red",
    linewidth=2.2,
    zorder=4
)

# NSI points (dark blue)
nsi.plot(
    ax=ax,
    color="#0b1a4a",
    markersize=6,
    edgecolor="black",
    linewidth=0.2,
    alpha=0.95,
    zorder=5
)

# ------------------------------------------------------------
# BASEMAP (CartoDB Positron)
# ------------------------------------------------------------
print("Adding basemap...")
try:
    cx.add_basemap(
        ax,
        source=POSITRON,
        zoom="auto",  # Changed from fixed zoom to auto
        alpha=1
    )
except Exception as e:
    print(f"Warning: Could not add basemap: {e}")
    print("Continuing without basemap...")

# ------------------------------------------------------------
# EXTENT
# ------------------------------------------------------------
minx, miny, maxx, maxy = boundary.total_bounds
pad = 4500  # meters
ax.set_xlim(minx - pad, maxx + pad)
ax.set_ylim(miny - pad, maxy + pad)

# ------------------------------------------------------------
# SCALE BAR
# ------------------------------------------------------------
try:
    scalebar = ScaleBar(
        dx=1,
        units="m",
        dimension="si-length",
        location="lower left",
        length_fraction=0.25,
        box_alpha=0.6,
        font_properties={'size': 10}
    )
    ax.add_artist(scalebar)
except Exception as e:
    print(f"Warning: Could not add scale bar: {e}")

# ------------------------------------------------------------
# NORTH ARROW
# ------------------------------------------------------------
x0, x1 = ax.get_xlim()
y0, y1 = ax.get_ylim()

arrow_x = x1 - (x1 - x0) * 0.06
arrow_y = y1 - (y1 - y0) * 0.10

ax.annotate(
    "N",
    xy=(arrow_x, arrow_y),
    xytext=(arrow_x, arrow_y - (y1 - y0) * 0.08),
    ha="center",
    va="center",
    fontsize=18,
    fontweight="bold",
    arrowprops=dict(
        facecolor="black",
        edgecolor="black",
        width=6,
        headwidth=18,
        headlength=15
    ),
    zorder=10
)

# ------------------------------------------------------------
# LEGEND
# ------------------------------------------------------------
legend_items = [
    Line2D([0], [0], marker="o", color="w", label="NSI Buildings",
           markerfacecolor="#0b1a4a", markeredgecolor="black", markersize=7, linewidth=0),
    Patch(facecolor="#f3c7c7", edgecolor="none", alpha=0.55, label="Chatham Parcel (2019)"),
    Patch(facecolor="none", edgecolor="red", linewidth=2.2, label="Chatham Boundary"),
]

ax.legend(
    handles=legend_items,
    loc="lower right",
    frameon=True,
    framealpha=0.9,
    fontsize=10
)

# ------------------------------------------------------------
# FINALIZE
# ------------------------------------------------------------
ax.set_axis_off()

print(f"Saving map to: {OUT_PNG}")
plt.savefig(
    OUT_PNG,
    dpi=400,
    bbox_inches="tight",
    facecolor="white"
)
plt.show()

print(f"\n✓ Map saved successfully to: {OUT_PNG}")
print(f"  Final features plotted:")
print(f"    - {len(nsi)} NSI buildings")
print(f"    - {len(parcels)} parcels")
print(f"    - {len(boundary)} boundary feature(s)")
