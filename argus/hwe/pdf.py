"""PDF-Export der aktuellen Ansicht (Karte mit Strassenkarte, Tabelle, Hinweise) - nur mit matplotlib, offline."""
import io

import geopandas as gpd
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib.backends.backend_pdf import PdfPages  # noqa: E402

from . import karte, pfade  # noqa: E402


def erzeuge(titel: str, untertitel: str, f, n_zeige: int, streng: int, norm: float, hinweise: list[str], fusszeile: str) -> bytes:
    """f: DataFrame (Index zelle_id) mit faktor, erwartet, rang, ortsteil. Gezeigt werden die n_zeige Kacheln mit dem besten Rang."""
    st = pfade.statisch()
    raster = gpd.read_file(st / "raster_500m.gpkg").to_crs(25832)
    gebiet = gpd.read_file(st / "pk35.geojson").to_crs(25832)
    z = f[f.rang <= n_zeige]
    r = raster.merge(z[["faktor", "rang"]], left_on="zelle_id", right_index=True)
    buf = io.BytesIO()
    with PdfPages(buf) as pdf:
        fig = plt.figure(figsize=(8.27, 11.69))
        fig.text(0.06, 0.965, titel, fontsize=15, fontweight="bold", va="top")
        fig.text(0.06, 0.94, untertitel, fontsize=10, va="top", color="#333333")
        ax = fig.add_axes([0.04, 0.40, 0.92, 0.52])
        karte.zeichne_basis(ax, gebiet, namen=True, schrift=6.5)
        if len(r):
            vmax = max(float(f.faktor.max()), 1.01)
            r.plot(column="faktor", cmap="YlOrRd", vmin=0, vmax=vmax, ax=ax, edgecolor="#444444", linewidth=0.5, alpha=0.65, zorder=4,
                   legend=True, legend_kwds={"label": "Faktor gegenueber Normal (1,0 = normal)", "shrink": 0.6})
        gebiet.boundary.plot(ax=ax, color="#1144cc", linewidth=1.3, zorder=5)
        for row in r[r.rang <= 10].itertuples():
            c = row.geometry.centroid
            ax.text(c.x, c.y, str(int(row.rang)), color="black", ha="center", va="center", fontsize=7, fontweight="bold", zorder=9)
        ax.text(0.995, 0.005, "Karte: (c) OpenStreetMap-Mitwirkende", transform=ax.transAxes, ha="right", fontsize=5.5, zorder=9)
        ax.set_axis_off()
        # Tabelle
        top = z.sort_values("rang").head(10)
        y = 0.375
        fig.text(0.06, y, f"Hoechstbewertete Kacheln ({len(z)} von {len(f)} gezeigt)", fontsize=10, fontweight="bold", va="top")
        y -= 0.022
        fig.text(0.06, y, "Rang", fontsize=8, fontweight="bold", va="top")
        fig.text(0.14, y, "Naechster Ortsteil", fontsize=8, fontweight="bold", va="top")
        fig.text(0.46, y, "Wahrscheinlichkeit", fontsize=8, fontweight="bold", va="top")
        fig.text(0.62, y, "Faktor", fontsize=8, fontweight="bold", va="top")
        fig.text(0.72, y, "Erwartete Faelle", fontsize=8, fontweight="bold", va="top")
        for row in top.itertuples():
            y -= 0.0185
            fig.text(0.06, y, str(row.rang), fontsize=8, va="top")
            fig.text(0.14, y, str(row.ortsteil), fontsize=8, va="top")
            fig.text(0.46, y, row.wahr, fontsize=8, va="top")
            fig.text(0.62, y, f"{row.faktor:.2f}", fontsize=8, va="top")
            fig.text(0.72, y, f"{row.erwartet:.4f}", fontsize=8, va="top")
        y -= 0.035
        for h in hinweise:
            fig.text(0.06, y, h, fontsize=7.5, va="top", color="#222222", wrap=True)
            y -= 0.022 * (1 + len(h) // 115)
        fig.text(0.06, 0.02, fusszeile, fontsize=6.5, color="#555555", va="bottom")
        pdf.savefig(fig)
        plt.close(fig)
    return buf.getvalue()


def highlights(titel: str, untertitel: str, top, hinweise: list[str], fusszeile: str) -> bytes:
    """top: DataFrame mit zelle_id, rang, wann, ortsteil, faktor, rate, lon, lat. Eine A4-Seite: Karte mit nummerierten Kacheln + Liste (mehrere Nummern pro Kachel mit Komma)."""
    st = pfade.statisch()
    gebiet = gpd.read_file(st / "pk35.geojson").to_crs(25832)
    buf = io.BytesIO()
    with PdfPages(buf) as pdf:
        fig = plt.figure(figsize=(8.27, 11.69))
        fig.text(0.06, 0.965, titel, fontsize=15, fontweight="bold", va="top")
        fig.text(0.06, 0.94, untertitel, fontsize=10, va="top", color="#333333")
        ax = fig.add_axes([0.04, 0.42, 0.92, 0.50])
        karte.zeichne_basis(ax, gebiet, namen=True, schrift=6.5)
        gebiet.boundary.plot(ax=ax, color="#1144cc", linewidth=1.3, zorder=5)
        raster = gpd.read_file(st / "raster_500m.gpkg").to_crs(25832)
        nummern = top.groupby("zelle_id").rang.apply(lambda x: ", ".join(str(int(v)) for v in sorted(x)))
        stark = top.groupby("zelle_id").faktor.max()
        r = raster.merge(stark.rename("faktor"), left_on="zelle_id", right_index=True)
        r.plot(column="faktor", cmap="YlOrRd", vmin=0, vmax=max(float(stark.max()), 1.01), ax=ax, edgecolor="#444444", linewidth=0.6, alpha=0.7, zorder=4,
               legend=True, legend_kwds={"label": "Faktor gegenueber Normal (1,0 = normal)", "shrink": 0.6})
        for row in r.itertuples():
            c = row.geometry.centroid
            ax.text(c.x, c.y, nummern[row.zelle_id], color="white" if row.faktor >= 0.6 * max(float(stark.max()), 1.01) else "black", ha="center", va="center", fontsize=7, fontweight="bold", zorder=9)
        ax.text(0.995, 0.005, "Karte: (c) OpenStreetMap-Mitwirkende", transform=ax.transAxes, ha="right", fontsize=5.5, zorder=9)
        ax.set_axis_off()
        y = 0.395
        fig.text(0.06, y, "Highlights", fontsize=10, fontweight="bold", va="top")
        y -= 0.024
        for r in top.itertuples():
            fig.text(0.06, y, f"{r.rang}.", fontsize=8.5, fontweight="bold", va="top")
            fig.text(0.10, y, r.wann, fontsize=8.5, va="top")
            fig.text(0.50, y, str(r.ortsteil), fontsize=8.5, va="top")
            fig.text(0.70, y, f"{r.wahr}  (Faktor {r.faktor:.1f})", fontsize=8.5, va="top")
            y -= 0.0185 if len(top) <= 14 else 0.0155
        y -= 0.02
        for h in hinweise:
            fig.text(0.06, y, h, fontsize=7.5, va="top", color="#222222")
            y -= 0.02
        fig.text(0.06, 0.02, fusszeile, fontsize=6.5, color="#555555", va="bottom")
        pdf.savefig(fig)
        plt.close(fig)
    return buf.getvalue()
