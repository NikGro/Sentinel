"""Auswertung auf Tag/Nacht-Ebene: Anteil der tatsaechlichen Faelle in den top-k bewerteten Zellen."""
import numpy as np
import pandas as pd


def blocke(df):
    """Tag/Nacht-Blocke: Nacht-Stunden vor 12 Uhr gehoeren zur Nacht des Vortags."""
    d = pd.to_datetime(df.datum)
    dunkel = df.ist_dunkel.values == 1
    d = d.where(~(dunkel & (df.stunde.values < 12)), d - pd.Timedelta(days=1))
    return (d.dt.strftime("%Y-%m-%d") + np.where(dunkel, "_N", "_T")).values


def trefferquote(meta, score, k):
    """Je Block: Fallgewicht in den top-k Zellen (nach Score) und gesamt."""
    t = pd.DataFrame({"b": blocke(meta), "z": meta.zelle_idx.values, "s": score, "y": meta.y.values})
    g = t.groupby(["b", "z"], as_index=False).agg(s=("s", "sum"), y=("y", "sum"))
    g = g.sort_values(["b", "s"], ascending=[True, False])
    g["rang"] = g.groupby("b").cumcount()
    g["top"] = np.where(g.rang < k, g.y, 0.0)
    return g.groupby("b").agg(top=("top", "sum"), ges=("y", "sum"))


def tagesarray(res):
    return res.groupby(res.index.str.slice(0, 10))[["top", "ges"]].sum()


def ci_quote(res, n=1000, seed=1):
    """Treffer-Anteil mit 95-%-Intervall (Neuziehen ganzer Tage)."""
    arr = tagesarray(res).values
    rng = np.random.default_rng(seed)
    q = [arr[i].sum(axis=0) for i in (rng.integers(0, len(arr), len(arr)) for _ in range(n))]
    q = np.array([s[0] / s[1] for s in q])
    return arr[:, 0].sum() / arr[:, 1].sum(), np.percentile(q, [2.5, 97.5])


def ci_differenz(res_a, res_b, n=1000, seed=1):
    """Unterschied der Treffer-Anteile (a minus b); gleiche Tage werden gemeinsam gezogen."""
    ta, tb = tagesarray(res_a), tagesarray(res_b)
    tage = ta.index.intersection(tb.index)
    a, b = ta.loc[tage].values, tb.loc[tage].values
    rng = np.random.default_rng(seed)
    d = []
    for _ in range(n):
        i = rng.integers(0, len(a), len(a))
        sa, sb = a[i].sum(axis=0), b[i].sum(axis=0)
        d.append(sa[0] / sa[1] - sb[0] / sb[1])
    punkt = a[:, 0].sum() / a[:, 1].sum() - b[:, 0].sum() / b[:, 1].sum()
    return punkt, np.percentile(d, [2.5, 97.5])
