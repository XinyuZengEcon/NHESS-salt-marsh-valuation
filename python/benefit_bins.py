# -*- coding: utf-8 -*-
"""
Shared marsh-benefit classes for Figure 10 (same legend and colors in both panels)
red = negative, white with grey edge = zero (drawn first and smaller), blues = positive ($1000)
"""
import numpy as np
import pandas as pd
from matplotlib.lines import Line2D

BENEF_LABELS = ["< 0", "0", "0–4", "4–8", "8–16", "> 16"]
BENEF_COLORS = {"< 0": "#d7301f", "0": "#ffffff",
                "0–4": "#c6dbef", "4–8": "#6baed6", "8–16": "#2171b5", "> 16": "#08306b"}

def benefit_class(b):
    # b: benefit in $1000; exact zeros (same damage with and without marsh) get their own class
    cond = [b < 0, b.abs() < 1e-9, b <= 4, b <= 8, b <= 16, b > 16]
    return pd.Series(np.select(cond, BENEF_LABELS, default="NA"), index=b.index)

def plot_benefit_points(ax, gdf, b, markersize=20):
    cat = benefit_class(b)
    handles = []
    #zeros first and smaller, so nonzero benefits are drawn on top
    for lab in ["0"] + [l for l in BENEF_LABELS if l != "0"]:
        sel = cat.index[cat == lab]
        if len(sel) > 0:
            if lab == "0":
                gdf.loc[sel].plot(ax=ax, color=BENEF_COLORS[lab], edgecolor="#969696",
                                  linewidth=0.4, markersize=markersize * 0.5, zorder=4)
            else:
                gdf.loc[sel].plot(ax=ax, color=BENEF_COLORS[lab], markersize=markersize, zorder=5)
    #legend in the original order; both panels show the same legend
    for lab in BENEF_LABELS:
        edge = "#969696" if lab == "0" else BENEF_COLORS[lab]
        handles.append(Line2D([0], [0], marker="o", color="w", label=lab,
                              markerfacecolor=BENEF_COLORS[lab], markeredgecolor=edge, markersize=8))
    print(cat.value_counts())
    return handles



# CARTO raster tiles need a free key since Sep 2026 (else "API KEY REQUIRED" tiles)
# key from https://carto.com/basemaps/apikey ; set the environment variable CARTO_KEY before running
import os
import contextily as ctx
import xyzservices as xyz
CARTO_KEY = os.environ.get("CARTO_KEY", "")
_p = ctx.providers.CartoDB.Positron
#xyzservices >= 2026.9 has ?key={apikey} in the url; older versions have no key field
_url = _p["url"] if "{apikey}" in _p["url"] else _p["url"] + "?key={apikey}"
POSITRON = xyz.TileProvider({**_p, "url": _url, "apikey": CARTO_KEY})
