# -*- coding: utf-8 -*-
"""
Created on Mon Aug 25 00:46:23 2025

@author: Xinyu Zeng
"""

# -*- coding: utf-8 -*-
"""
Created on Sun Aug 24 22:39:06 2025

@author: Xinyu Zeng
"""

import os
import numpy as np
import pandas as pd
import geopandas as gpd
import matplotlib as mpl
import matplotlib.pyplot as plt
import contextily as ctx
import rasterio

from shapely.geometry import box
from pyproj import Transformer
from matplotlib.lines import Line2D
from matplotlib.patches import Rectangle
from mpl_toolkits.axes_grid1.inset_locator import inset_axes
from matplotlib.offsetbox import AnchoredOffsetbox, TextArea, VPacker, DrawingArea
from matplotlib.patches import FancyArrow
from matplotlib_scalebar.scalebar import ScaleBar

import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from benefit_bins import plot_benefit_points, POSITRON

# ---------- paths: data/ and output/ in the replication folder ----------
BASE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
BASE_OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output")


# ------------------ Global font setup ------------------
mpl.rcParams["font.family"] = "Times New Roman"
mpl.rcParams["axes.labelsize"] = 16
mpl.rcParams["axes.labelweight"] = "bold"
mpl.rcParams["xtick.labelsize"] = 12
mpl.rcParams["ytick.labelsize"] = 12
mpl.rcParams["axes.titlesize"] = 16
mpl.rcParams["axes.titleweight"] = "bold"

# ---------- helper that makes ONE map and saves it ----------
def plot_storm_map(
    storm_id: str,
    damage_col: str,
    tif_relpath: str,                         # path relative to base_path
    base_path: str = BASE_PATH,
    points_excel_relpath: str = r"simulation/Chatham_east_map.xlsx",
    boundary_shp_relpath: str = r"Geographic_Data/chatham/Chatham Boundary.shp",
    out_dir: str = None,                      # default below (update_meter\storm{storm_id})
    out_name: str = None,                     # default below
    target_crs: str = "EPSG:3857"
):
    """
    storm_id: like "0157", "1313"
    damage_col: column in points table to split positive/negative points
    tif_relpath: e.g. r"Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif"
    """

    # ---------- load inputs ----------
    # points from Excel -> GeoDataFrame
    points_excel_path = os.path.join(base_path, points_excel_relpath)
    if not os.path.exists(points_excel_path):
        raise FileNotFoundError(f"Points Excel not found: {points_excel_path}")
    pts_df = pd.read_excel(points_excel_path)
    if not {"x", "y"}.issubset(pts_df.columns):
        raise KeyError("Expected 'x' and 'y' columns in the Excel file.")
        
    pts_df = pts_df.dropna(subset=[damage_col])

    chatham_gdf = gpd.GeoDataFrame(
        pts_df,
        geometry=gpd.points_from_xy(pts_df["x"], pts_df["y"]),
        crs="EPSG:4326"
    )

    # boundary shapefile
    boundary_path = os.path.join(base_path, boundary_shp_relpath)
    if not os.path.exists(boundary_path):
        raise FileNotFoundError(f"Boundary shapefile not found: {boundary_path}")
    chatham_boundary = gpd.read_file(boundary_path)

    # raster
    raster_path = os.path.join(base_path, tif_relpath)
    if not os.path.exists(raster_path):
        raise FileNotFoundError(f"Raster not found: {raster_path}")
    raster = rasterio.open(raster_path)
    rdata = raster.read(1)
    nodata_val = raster.nodata if raster.nodata is not None else -99999
    rmask = np.where((rdata == nodata_val) | np.isnan(rdata), np.nan, rdata)
    if np.all(np.isnan(rmask)):
        raster.close()
        raise ValueError("All raster values are NaN after masking.")
    data_max = float(np.nanmax(rmask))

    # ---------- figure ----------
    fig = plt.figure(figsize=(15, 12))
    fig.set_constrained_layout(True)
    ax = fig.add_subplot(1, 1, 1)

    # project to Web Mercator
    chatham_boundary_merc = chatham_boundary.to_crs(target_crs)
    chatham_gdf_merc = chatham_gdf.to_crs(target_crs)

    # bounds from vectors
    pt_minx, pt_miny, pt_maxx, pt_maxy = chatham_gdf_merc.total_bounds
    co_minx, co_miny, co_maxx, co_maxy = chatham_boundary_merc.total_bounds
    xmin = min(pt_minx, co_minx); ymin = min(pt_miny, co_miny)
    xmax = max(pt_maxx, co_maxx); ymax = max(pt_maxy, co_maxy)
    xpad = (xmax - xmin) * 0.05; ypad = (ymax - ymin) * 0.05
    ax.set_xlim(xmin - xpad, xmax + xpad)
    ax.set_ylim(ymin - ypad, ymax + ypad)
    bounds = [xmin, ymin, xmax, ymax]

    # transform raster bounds to Mercator
    try:
        src_crs = raster.crs or "EPSG:4269"
        transformer = Transformer.from_crs(src_crs, target_crs, always_xy=True)
        left_geo, bottom_geo, right_geo, top_geo = raster.bounds
        left_merc, bottom_merc = transformer.transform(left_geo, bottom_geo)
        right_merc, top_merc   = transformer.transform(right_geo, top_geo)
        use_mercator = True
    except Exception:
        use_mercator = False

    # basemap
    try:
        ctx.add_basemap(ax, source=POSITRON, zoom=12, alpha=1)
    except Exception as e:
        print(f"Basemap warning: {e}")

    # raster layer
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
    benef_col = damage_col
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

    # Dummy header (bold section title)
    dummy_marsh = mpatches.Patch(color="none", label="Marsh Benefit (NFIP, $1000)")

    # Boundary handle
    boundary_handle = Line2D([0], [0], color="black", lw=2, label="Chatham Boundary")

    # Combine handles
    combined_handles = [dummy_marsh] + benef_legend_handles + [boundary_handle]

    # Legend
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

    # Style legend text
    for txt in leg.get_texts():
        txt.set_fontfamily("Times New Roman")
        txt.set_fontsize(20)
        if txt.get_text() == "Marsh Benefit (NFIP, $1000)":
            txt.set_weight("bold")

    leg.get_title().set_fontfamily("Times New Roman")
    leg.get_title().set_weight("bold")
    leg.get_title().set_fontsize(18)

    # ---------- North arrow ----------
    arrow_area = DrawingArea(40, 80, 0, 0)
    arrow = FancyArrow(20, 10, 0, 50, width=6, head_width=20, head_length=20, color='black')
    arrow_area.add_artist(arrow)
    north_label = TextArea("N", textprops=dict(color='black', size=16, weight='bold'))
    north_arrow = VPacker(children=[north_label, arrow_area], align="center", pad=0, sep=2)
    anchor = AnchoredOffsetbox(loc='upper left', child=north_arrow, pad=0.4, frameon=False, borderpad=1.0)
    ax.add_artist(anchor)

    # ---------- Scale bar ----------
    scalebar = ScaleBar(dx=1, units='m', dimension='si-length',
                        length_fraction=0.1, location='lower right',
                        scale_loc='bottom', box_alpha=1, color='black',
                        border_pad=0.5, pad=0.4,
                        font_properties={'family':'Times New Roman','weight':'bold','size':10})
    ax.add_artist(scalebar)

    # ---------- Inset regional map ----------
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
        # study area box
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

    # ---- SAVE FIGURE ----
    if out_dir is None:
        base_out = BASE_OUT
        out_dir = base_out  # same folder as R output (Model_Sensitivity.R)
    os.makedirs(out_dir, exist_ok=True)
    if out_name is None:
        out_name = f"MarshBenefit_NFIP_actual_storm_{storm_id}_map.png"
    out_path = os.path.join(out_dir, out_name)

    plt.savefig(out_path, dpi=300, bbox_inches="tight")
    plt.show()
    raster.close()
    print(f"Saved: {out_path}")


# ---- Calls ----
plot_storm_map(
    storm_id="0157",
    damage_col="damage0157_difference_3",
    tif_relpath=r"Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif"
)

plot_storm_map(
    storm_id="1313",
    damage_col="damage1313_difference_3",
    tif_relpath=r"Geographic_Data/storm/Storm_1313/maxele_depth_Storm_1313.tif"
)
