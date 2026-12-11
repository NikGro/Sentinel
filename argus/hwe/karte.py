"""Gemeinsame Kartenzeichnung: Hintergrund (Gruen, Wasser, Strassen, Bahn, Namen) + eingefaerbte Zellen."""
import geopandas as gpd
import numpy as np

from . import pfade

_BASIS = {}
BREITE = {"motorway": 1.8, "trunk": 1.6, "primary": 1.4, "secondary": 1.1, "tertiary": 0.8, "unclassified": 0.45,
          "residential": 0.35, "living_street": 0.3}


def basis(pfad=None):
    pfad = str(pfad or pfade.statisch() / "basiskarte.gpkg")
    if pfad not in _BASIS:
        d = {}
        for k in ("strassen", "bahn", "wasser", "gruen", "orte", "stationen"):
            try:
                d[k] = gpd.read_file(pfad, layer=k)
            except Exception:
                d[k] = None
        _BASIS[pfad] = d
    return _BASIS[pfad]


def zeichne_basis(ax, gebiet, namen=True, schrift=7):
    b = basis()
    minx, miny, maxx, maxy = gebiet.total_bounds
    m = 400
    ax.set_xlim(minx - m, maxx + m)
    ax.set_ylim(miny - m, maxy + m)
    ax.set_facecolor("#f4f1ea")
    if b["gruen"] is not None:
        b["gruen"].plot(ax=ax, color="#cfe5c0", linewidth=0, zorder=1)
    if b["wasser"] is not None:
        w = b["wasser"]
        w[w.geom_type.isin(["Polygon", "MultiPolygon"])].plot(ax=ax, color="#a9cdee", linewidth=0, zorder=1)
        w[w.geom_type.isin(["LineString", "MultiLineString"])].plot(ax=ax, color="#a9cdee", linewidth=0.8, zorder=1)
    if b["strassen"] is not None:
        s = b["strassen"]
        for kl in ("residential", "living_street", "unclassified", "tertiary", "secondary", "primary", "trunk", "motorway"):
            x = s[s.klasse == kl]
            if len(x):
                x.plot(ax=ax, color="#ffffff" if kl in ("residential", "living_street", "unclassified") else "#f6c77a" if kl != "motorway" else "#e8956b",
                       linewidth=BREITE[kl], zorder=2)
    if b["bahn"] is not None:
        b["bahn"].plot(ax=ax, color="#777777", linewidth=0.7, linestyle="--", zorder=2)
    if namen:
        if b["orte"] is not None:
            for r in b["orte"].itertuples():
                if minx - m < r.geometry.x < maxx + m and miny - m < r.geometry.y < maxy + m:
                    ax.text(r.geometry.x, r.geometry.y, r.name, fontsize=schrift + 1, color="#222222", ha="center", zorder=6,
                            fontweight="bold", alpha=0.85, path_effects=_halo())
        if b["stationen"] is not None:
            for r in b["stationen"].itertuples():
                if minx < r.geometry.x < maxx and miny < r.geometry.y < maxy:
                    ax.plot(r.geometry.x, r.geometry.y, "s", color="#2255aa", markersize=3, zorder=6)
                    ax.text(r.geometry.x + 60, r.geometry.y + 40, r.name.replace("Hamburg-", ""), fontsize=schrift - 1,
                            color="#2255aa", zorder=6, path_effects=_halo())
        if b["strassen"] is not None:
            s = b["strassen"]
            haupt = s[(s.klasse.isin(["primary", "secondary", "trunk"])) & (s.name != "")].drop_duplicates("name")
            for r in haupt.itertuples():
                c = r.geometry.interpolate(0.5, normalized=True)
                if minx < c.x < maxx and miny < c.y < maxy:
                    ax.text(c.x, c.y, r.name, fontsize=schrift - 1.5, color="#7a5200", ha="center", zorder=6, path_effects=_halo())
    ax.set_aspect("equal")
    ax.set_xticks([]); ax.set_yticks([])


def _halo():
    import matplotlib.patheffects as pe
    return [pe.withStroke(linewidth=2, foreground="white")]


_BILD = {}


def zeichne_basis_bild(ax, gebiet, breite_px=420):
    """Schnelle Variante fuer viele kleine Karten: Hintergrund einmal als Bild rendern und wiederverwenden."""
    import matplotlib.pyplot as plt
    key = tuple(np.round(gebiet.total_bounds, 0))
    minx, miny, maxx, maxy = gebiet.total_bounds
    m = 400
    ext = (minx - m, maxx + m, miny - m, maxy + m)
    if key not in _BILD:
        h = (ext[3] - ext[2]) / (ext[1] - ext[0])
        fig = plt.figure(figsize=(breite_px / 100, breite_px * h / 100), dpi=100)
        ax0 = fig.add_axes([0, 0, 1, 1])
        zeichne_basis(ax0, gebiet, namen=False)
        ax0.set_axis_off()
        fig.canvas.draw()
        _BILD[key] = np.asarray(fig.canvas.buffer_rgba()).copy()
        plt.close(fig)
    ax.imshow(_BILD[key], extent=ext, origin="upper", zorder=1, interpolation="bilinear")
    ax.set_xlim(ext[0], ext[1])
    ax.set_ylim(ext[2], ext[3])
    ax.set_aspect("equal")
    ax.set_xticks([]); ax.set_yticks([])
