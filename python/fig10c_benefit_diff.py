# -*- coding: utf-8 -*-
"""
Figure 10, Panel C: USACE-based minus NFIP-derived marsh benefit ($1000)
same layout as Panel A/B (map_function_dd_actuall.py, map_function_actuall.py)
own diverging legend (purple = NFIP larger, orange = USACE larger), not red/blue as in A/B

@author: Xinyu Zeng
"""

import os
import numpy as np
import pandas as pd
import geopandas as gpd
import rasterio
import contextily as ctx
import matplotlib.pyplot as plt
import matplotlib as mpl
import matplotlib.patches as mpatches

from shapely.geometry import box
from pyproj import Transformer
from matplotlib.lines import Line2D
from matplotlib.patches import Rectangle, FancyArrow
from mpl_toolkits.axes_grid1.inset_locator import inset_axes
from matplotlib.offsetbox import AnchoredOffsetbox, TextArea, VPacker, DrawingArea
from matplotlib_scalebar.scalebar import ScaleBar

import sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from benefit_bins import POSITRON

# ---------- paths: data/ and output/ in the replication folder ----------
BASE_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
BASE_OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "output")

# ------------------ Global font setup ------------------
mpl.rcParams["font.family"] = "Times New Roman"
mpl.rcParams["axes.labelsize"] = 14
mpl.rcParams["axes.labelweight"] = "bold"

# ------------------ difference classes ($1000) ------------------
DIFF_LABELS = ["< −4", "−4–0", "0–4", "4–8", "> 8"]
DIFF_COLORS = {"< −4": "#542788", "−4–0": "#b2abd2",
               "0–4": "#fdb863", "4–8": "#e66101", "> 8": "#7f2704"}

def diff_class(d):
    cond = [d < -4, d < 0, d <= 4, d <= 8, d > 8]
    return pd.Series(np.select(cond, DIFF_LABELS, default="NA"), index=d.index)

def to_thou(v):
    v = pd.to_numeric(v, errors="coerce")
    return v / 1000.0 if np.nanmax(np.abs(v)) > 200 else v   # dollars -> $1000 (same heuristic as A/B)


def plot_diff_map(
    storm_id: str = "0157",
    base_path: str = BASE_PATH,
    nfip_relpath: str = r"simulation/Chatham_east_map.xlsx",
    usace_relpath: str = r"usace_result/Chatham_usace_damage.csv",
    boundary_relpath: str = r"Geographic_Data/chatham/Chatham Boundary.shp",
    tif_relpath: str = r"Geographic_Data/storm/Storm_0157/maxele_depth_Storm_0157.tif",
    target_crs: str = "EPSG:3857",
):
    # ----- benefits from both approaches -----
    nfip_col = f"damage{storm_id}_difference_3"
    nfip = pd.read_excel(os.path.join(base_path, nfip_relpath))
    nfip = nfip.dropna(subset=[nfip_col])
    nfip["b_nfip"] = to_thou(nfip[nfip_col])

    usace = pd.read_csv(os.path.join(base_path, usace_relpath))
    usace["b_usace"] = to_thou(usace[f"damage.noMarsh_{storm_id}"] - usace[f"damage.Marsh_{storm_id}"])
    usace = usace.dropna(subset=["b_usace"])

    # ----- match properties by location (same building points in both files) -----
    for d in (nfip, usace):
        d["xk"] = d["x"].round(6); d["yk"] = d["y"].round(6)
        d["k"] = d.groupby(["xk", "yk"]).cumcount()   # several properties at one point
    df = nfip[["xk", "yk", "k", "x", "y", "b_nfip"]].merge(
        usace[["xk", "yk", "k", "b_usace"]], on=["xk", "yk", "k"], how="inner")
    df["diff"] = df["b_usace"] - df["b_nfip"]
    print(f"NFIP {len(nfip)}, USACE {len(usace)}, matched {len(df)}")
    print(f"share USACE > NFIP: {(df['diff'] > 0).mean():.3f}")
    print(f"mean (sum) difference, $1000: {df['diff'].mean():.2f} ({df['diff'].sum():.0f})")

    gdf = gpd.GeoDataFrame(df, geometry=gpd.points_from_xy(df["x"], df["y"]), crs="EPSG:4326").to_crs(target_crs)
    boundary = gpd.read_file(os.path.join(base_path, boundary_relpath)).to_crs(target_crs)

    # ----- raster -----
    raster = rasterio.open(os.path.join(base_path, tif_relpath))
    rdata = raster.read(1)
    nodata_val = raster.nodata if raster.nodata is not None else -99999
    rmask = np.where((rdata == nodata_val) | np.isnan(rdata), np.nan, rdata)
    data_max = float(np.nanmax(rmask))

    # ----- figure -----
    fig = plt.figure(figsize=(15, 12))
    fig.set_constrained_layout(True)
    ax = fig.add_subplot(1, 1, 1)

    pt = gdf.total_bounds; co = boundary.total_bounds
    xmin, ymin = min(pt[0], co[0]), min(pt[1], co[1])
    xmax, ymax = max(pt[2], co[2]), max(pt[3], co[3])
    xpad = (xmax - xmin) * 0.05; ypad = (ymax - ymin) * 0.05
    ax.set_xlim(xmin - xpad, xmax + xpad)
    ax.set_ylim(ymin - ypad, ymax + ypad)
    bounds = [xmin, ymin, xmax, ymax]

    # basemap
    try:
        ctx.add_basemap(ax, source=POSITRON, zoom=12, alpha=1)
    except Exception as e:
        print(f"Basemap warning: {e}")

    # raster layer
    tr = Transformer.from_crs(raster.crs or "EPSG:4269", target_crs, always_xy=True)
    l, b = tr.transform(raster.bounds.left, raster.bounds.bottom)
    r, t = tr.transform(raster.bounds.right, raster.bounds.top)
    img = ax.imshow(rmask, extent=[l, r, b, t], cmap="binary", vmin=0, vmax=data_max,
                    origin="upper", alpha=0.8)

    boundary.boundary.plot(ax=ax, edgecolor="black", linewidth=2.5)

    # difference points
    cat = diff_class(gdf["diff"])
    handles = []
    for lab in DIFF_LABELS:
        sel = cat == lab
        if sel.any():
            gdf[sel].plot(ax=ax, color=DIFF_COLORS[lab], markersize=20)
        handles.append(Line2D([0], [0], marker="o", color="w", label=lab,
                              markerfacecolor=DIFF_COLORS[lab], markersize=8))
    print(cat.value_counts())

    # colorbar (water level), same position as A/B
    cax = fig.add_axes([0.22, -0.04, 0.56, 0.022])
    cbar = fig.colorbar(img, cax=cax, orientation="horizontal")
    cbar.set_label("Water Level (m)", fontsize=12)
    cbar.ax.tick_params(labelsize=10)

    # legend
    title = "USACE − NFIP Benefit ($1000)"
    leg = ax.legend(handles=[mpatches.Patch(color="none", label=title)] + handles +
                    [Line2D([0], [0], color="black", lw=2, label="Chatham Boundary")],
                    fontsize=20, loc="upper right", bbox_to_anchor=(0.995, 0.995),
                    borderaxespad=0.25, frameon=True, framealpha=0.95,
                    handlelength=1.3, labelspacing=0.45)
    for txt in leg.get_texts():
        txt.set_fontfamily("Times New Roman"); txt.set_fontsize(20)
        if txt.get_text() == title:
            txt.set_weight("bold")

    # north arrow
    arrow_area = DrawingArea(40, 80, 0, 0)
    arrow_area.add_artist(FancyArrow(20, 10, 0, 50, width=6, head_width=20, head_length=20, color="black"))
    north = VPacker(children=[TextArea("N", textprops=dict(color="black", size=16, weight="bold")), arrow_area],
                    align="center", pad=0, sep=2)
    ax.add_artist(AnchoredOffsetbox(loc="upper left", child=north, pad=0.4, frameon=False, borderpad=1.0))

    # scale bar
    ax.add_artist(ScaleBar(dx=1, units="m", dimension="si-length", length_fraction=0.1,
                           location="lower right", scale_loc="bottom", box_alpha=1, color="black",
                           border_pad=0.5, pad=0.4, font_properties={"weight": "bold", "size": 10}))

    # inset map
    try:
        se_bounds = gpd.GeoSeries([box(-83.5, 30.5, -79.5, 34.5)], crs="EPSG:4326").to_crs(target_crs).total_bounds
        inset_ax = inset_axes(ax, width="40%", height="40%", loc="lower left",
                              bbox_to_anchor=(0.02, 0.02, 0.5, 0.5), bbox_transform=ax.transAxes)
        inset_ax.set_xlim(se_bounds[0], se_bounds[2]); inset_ax.set_ylim(se_bounds[1], se_bounds[3])
        try:
            ctx.add_basemap(inset_ax, source=POSITRON, zoom=6, alpha=1, attribution=False)
        except Exception:
            inset_ax.set_facecolor("lightgray")
        cx, cy = (bounds[0] + bounds[2]) / 2, (bounds[1] + bounds[3]) / 2
        s = (se_bounds[2] - se_bounds[0]) * 0.2
        inset_ax.add_patch(Rectangle((cx - s / 2, cy - s / 2), s, s, facecolor="none",
                                     edgecolor="red", linewidth=1, zorder=15))
        inset_ax.set_xticks([]); inset_ax.set_yticks([])
        for sp in inset_ax.spines.values():
            sp.set_edgecolor("black"); sp.set_linewidth(2)
    except Exception as e:
        print(f"Inset warning: {e}")

    ax.set_axis_off()

    # ---- SAVE (same folder as Panel A/B and R output) ----
    os.makedirs(BASE_OUT, exist_ok=True)
    out_path = os.path.join(BASE_OUT, f"MarshBenefit_diff_USACE_NFIP_storm{storm_id}.png")
    plt.savefig(out_path, dpi=300, bbox_inches="tight")
    print(f"Saved: {out_path}")
    plt.show()
    raster.close()


plot_diff_map("0157")
