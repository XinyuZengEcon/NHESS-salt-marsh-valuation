# -*- coding: utf-8 -*-
"""
Created on Sun Aug 24 23:17:23 2025

@author: Xinyu Zeng
"""

import os
import numpy as np
import pandas as pd
import geopandas as gpd
import rasterio
import contextily as ctx
import matplotlib.pyplot as plt

from shapely.geometry import box
from pyproj import Transformer
from matplotlib.lines import Line2D
from matplotlib.patches import Rectangle, FancyArrow
from mpl_toolkits.axes_grid1.inset_locator import inset_axes
from matplotlib.offsetbox import AnchoredOffsetbox, TextArea, VPacker, DrawingArea
from matplotlib_scalebar.scalebar import ScaleBar
import matplotlib as mpl

import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from benefit_bins import plot_benefit_points, POSITRON

# ---------- paths: data/ and output/ in the replication folder ----------
BASE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
BASE_OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output")


# ------------------ Global font setup ------------------
mpl.rcParams["font.family"] = "Times New Roman"
mpl.rcParams["axes.labelsize"] = 14
mpl.rcParams["axes.labelweight"] = "bold"
mpl.rcParams["xtick.labelsize"] = 12
mpl.rcParams["ytick.labelsize"] = 12
mpl.rcParams["axes.titlesize"] = 16
mpl.rcParams["axes.titleweight"] = "bold"

def plot_usace_benefit_map(
    storm_id: str,
    base_path: str = BASE_PATH,
    csv_relpath: str = r"usace_result/Chatham_usace_damage.csv",
    boundary_relpath: str = r"Geographic_Data/chatham/Chatham Boundary.shp",
    tif_relpath: str = r"Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif",
    zero_na: str = "exclude",   # "exclude" (default) or "gray"
    target_crs: str = "EPSG:3857",
):
    """
    Make a USACE-style marsh benefit map for a single storm.

    Parameters
    ----------
    storm_id : str
        e.g., "0157", "1313", "1047"
    base_path : str
        Root data folder (same as your `path` variable).
    csv_relpath : str
        Relative path to CSV with columns damage.noMarsh_XXXX, damage.Marsh_XXXX, x, y.
    boundary_relpath : str
        Relative path to Chatham boundary shapefile.
    tif_relpath : str
        Relative path to the maxele depth raster for this storm.
    zero_na : {"exclude", "gray"}
        - "exclude": drop 0/NaN benefits from the plot
        - "gray": keep them as a third category (Zero/NA) in gray
    target_crs : str
        Projection for plotting/basemap.
    """

    # ----- paths -----
    csv_path = os.path.join(base_path, csv_relpath)
    boundary_path = os.path.join(base_path, boundary_relpath)
    tif_path = os.path.join(base_path, tif_relpath)

    if not os.path.exists(csv_path):
        raise FileNotFoundError(f"CSV not found: {csv_path}")
    if not os.path.exists(boundary_path):
        raise FileNotFoundError(f"Boundary not found: {boundary_path}")
    if not os.path.exists(tif_path):
        raise FileNotFoundError(f"Raster not found: {tif_path}")

    # ----- load & prep tabular → GeoDataFrame -----
    df = pd.read_csv(csv_path)
    no_marsh_col = f"damage.noMarsh_{storm_id}"
    marsh_col    = f"damage.Marsh_{storm_id}"
    benefit_col  = f"benefit_{storm_id}"

    if benefit_col not in df.columns:
        if no_marsh_col not in df.columns or marsh_col not in df.columns:
            raise KeyError(f"Missing columns '{no_marsh_col}' or '{marsh_col}' in {csv_path}")
        df[benefit_col] = df[no_marsh_col] - df[marsh_col]
    
    df = df.dropna(subset=[benefit_col])


    chatham_gdf = gpd.GeoDataFrame(
        df,
        geometry=gpd.points_from_xy(df['x'], df['y']),
        crs="EPSG:4326"
    )
    chatham_boundary = gpd.read_file(boundary_path)

    # ----- raster open & mask -----
    raster = rasterio.open(tif_path)
    rdata = raster.read(1)
    nodata_val = raster.nodata if raster.nodata is not None else -99999
    rmask = np.where((rdata == nodata_val) | np.isnan(rdata), np.nan, rdata)
    if np.all(np.isnan(rmask)):
        raster.close()
        raise ValueError("All raster values are NaN after masking.")
    data_max = float(np.nanmax(rmask))

    # ----- projection -----
    chatham_boundary_merc = chatham_boundary.to_crs(target_crs)
    chatham_gdf_merc = chatham_gdf.to_crs(target_crs)

    # bounds from vectors
    pt_minx, pt_miny, pt_maxx, pt_maxy = chatham_gdf_merc.total_bounds
    co_minx, co_miny, co_maxx, co_maxy = chatham_boundary_merc.total_bounds
    xmin = min(pt_minx, co_minx); ymin = min(pt_miny, co_miny)
    xmax = max(pt_maxx, co_maxx); ymax = max(pt_maxy, co_maxy)
    xpad = (xmax - xmin) * 0.05; ypad = (ymax - ymin) * 0.05

    # transform raster bounds to target CRS
    try:
        src_crs = raster.crs or "EPSG:4269"
        transformer = Transformer.from_crs(src_crs, target_crs, always_xy=True)
        left_geo, bottom_geo, right_geo, top_geo = raster.bounds
        left_merc, bottom_merc = transformer.transform(left_geo, bottom_geo)
        right_merc, top_merc   = transformer.transform(right_geo, top_geo)
        use_mercator = True
    except Exception as e:
        print(f"Raster bound transform warning: {e}")
        use_mercator = False

    # ----- figure -----
    fig = plt.figure(figsize=(15, 12))
    fig.set_constrained_layout(True)
    ax = fig.add_subplot(1, 1, 1)
    ax.set_xlim(xmin - xpad, xmax + xpad)
    ax.set_ylim(ymin - ypad, ymax + ypad)
    bounds = [xmin, ymin, xmax, ymax]

    # basemap
    try:
        ctx.add_basemap(ax, source=POSITRON, zoom=12, alpha=1)
    except Exception as e:
        print(f"Basemap warning: {e}")

    # raster
    if use_mercator:
        img = ax.imshow(
            rmask, extent=[left_merc, right_merc, bottom_merc, top_merc],
            cmap='binary', vmin=0, vmax=data_max, origin='upper', alpha=0.8
        )
    else:
        img = ax.imshow(
            rmask, extent=[raster.bounds.left, raster.bounds.right, raster.bounds.bottom, raster.bounds.top],
            cmap='binary', vmin=0, vmax=data_max, origin='upper', alpha=0.8
        )

    # boundary
    chatham_boundary_merc.boundary.plot(ax=ax, edgecolor='black', linewidth=2.5)

   
    # ------------------ benefit points (fixed classes shared by both panels, in $1000) ------------------
    benef_col = benefit_col
    benef_raw = pd.to_numeric(chatham_gdf_merc[benef_col], errors="coerce")
    benef_thou = benef_raw / 1000.0 if np.nanmax(np.abs(benef_raw)) > 200 else benef_raw  # heuristic: dollars -> $1000
    benef_legend_handles = plot_benefit_points(ax, chatham_gdf_merc, benef_thou)

    # ---------- Colorbar for the raster (water level) ----------
    plt.subplots_adjust(bottom=0.18)
    cax = fig.add_axes([0.22, -0.04, 0.56, 0.022])
    cbar = fig.colorbar(img, cax=cax, orientation="horizontal")
    cbar.set_label("Water Level (m)", fontsize=12)
    cbar.ax.tick_params(labelsize=10)

    # ------------------ Build Marsh Benefit Legend ------------------
    import matplotlib.patches as mpatches
    dummy_marsh = mpatches.Patch(color="none", label="Marsh Benefit (USACE, $1000)")
    boundary_handle = Line2D([0], [0], color="black", lw=2, label="Chatham Boundary")

    combined_handles = [dummy_marsh] + benef_legend_handles + [boundary_handle]

    leg = ax.legend(
        handles=combined_handles,
        fontsize=20,
        loc="upper right",
        bbox_to_anchor=(0.995, 0.995),
        borderaxespad=0.25,
        frameon=True,
        framealpha=0.95,
        handlelength=1.3,
        labelspacing=0.45,
    )
    for txt in leg.get_texts():
        txt.set_fontfamily("Times New Roman")
        txt.set_fontsize(20)
        if txt.get_text() == "Marsh Benefit (USACE, $1000)":
            txt.set_weight("bold")
    leg.get_title().set_fontfamily("Times New Roman")
    leg.get_title().set_weight("bold")
    leg.get_title().set_fontsize(16)

    # north arrow
    arrow_area = DrawingArea(40, 80, 0, 0)
    arrow = FancyArrow(20, 10, 0, 50, width=6, head_width=20, head_length=20, color='black')
    arrow_area.add_artist(arrow)
    north_label = TextArea("N", textprops=dict(color='black', size=16, weight='bold'))
    north_arrow = VPacker(children=[north_label, arrow_area], align="center", pad=0, sep=2)
    anchor = AnchoredOffsetbox(loc='upper left', child=north_arrow, pad=0.4, frameon=False, borderpad=1.0)
    ax.add_artist(anchor)

    # scale bar
    scalebar = ScaleBar(dx=1, units='m', dimension='si-length',
                        length_fraction=0.1, location='lower right',
                        scale_loc='bottom', box_alpha=1, color='black',
                        border_pad=0.5, pad=0.4, font_properties={'weight': 'bold', 'size': 10})
    ax.add_artist(scalebar)

    # inset map
    try:
        se_geo = gpd.GeoSeries([box(-83.5, 30.5, -79.5, 34.5)], crs="EPSG:4326").to_crs(target_crs)
        se_bounds = se_geo.total_bounds
        inset_ax = inset_axes(ax, width="40%", height="40%", loc='lower left',
                              bbox_to_anchor=(0.02, 0.02, 0.5, 0.5), bbox_transform=ax.transAxes)
        inset_ax.set_xlim(se_bounds[0], se_bounds[2])
        inset_ax.set_ylim(se_bounds[1], se_bounds[3])
        try:
            ctx.add_basemap(inset_ax, source=POSITRON, zoom=6, alpha=1, attribution=False)
        except Exception:
            inset_ax.set_facecolor('lightgray')
        cx, cy = (bounds[0]+bounds[2])/2, (bounds[1]+bounds[3])/2
        study_size = (se_bounds[2]-se_bounds[0]) * 0.2
        study_rect = Rectangle((cx - study_size/2, cy - study_size/2),
                               study_size, study_size, facecolor='none', edgecolor='red', linewidth=1, zorder=15)
        inset_ax.add_patch(study_rect)
        inset_ax.set_xticks([]); inset_ax.set_yticks([])
        for spine in inset_ax.spines.values():
            spine.set_edgecolor('black'); spine.set_linewidth(2)
    except Exception as e:
        print(f"Inset warning: {e}")

    ax.set_axis_off()

    # ---- SAVE ----
    base_out = BASE_OUT
    out_dir = base_out  # same folder as R output (Model_Sensitivity.R)
    os.makedirs(out_dir, exist_ok=True)
    out_name = f"MarshBenefit_USACE_actual_storm{storm_id}.png"
    out_path = os.path.join(out_dir, out_name)

    plt.savefig(out_path, dpi=300, bbox_inches="tight")
    plt.show()
    raster.close()
    print(f"Saved: {out_path}")



# call the function
# 0157
plot_usace_benefit_map(
    storm_id="0157",
    tif_relpath=r"Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif",
    zero_na="exclude"   # or "exclude"
)

# 1313
plot_usace_benefit_map(
    storm_id="1313",
    tif_relpath=r"Geographic_Data/storm/Storm_1313/maxele_depth_Storm_1313.tif",
    zero_na="exclude"
)
