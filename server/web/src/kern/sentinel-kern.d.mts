type Nullable<T> = T | null | undefined
declare function KtSingleton<T>(): T & (abstract new() => any);
/** @deprecated  */
export declare const initHook: {
    get(): any;
};
export declare class WebLage {
    constructor();
    empfangen(text: string): void;
    quellen(jetztMs: number, zoom: number, ausgeblendeteEbenen: Array<string>, ausgeblendeteZielarten: Array<string>, ausgeblendeteGruppen: Array<string>): string;
    oepnvFahrzeuge(jetztMs: number, ausgeblendeteEbenen: Array<string>): string;
    get liveMinZoomFahrzeuge(): number;
    get liveMinZoomHalte(): number;
    get liveAktualisierenMs(): number;
    liveUebernehmen(fahrzeugeJson: Nullable<string>, halteJson: Nullable<string>): void;
    liveAus(): void;
    get liveZuGross(): boolean;
    liveHalteGeoJson(): string;
    liveLinien(text: string): string;
    liveFilter(name: Nullable<string>): void;
    liveLinienMitte(name: string): Nullable<Array<number>>;
    stilAdresse(grundkarte: string, dunkel: boolean, dreiD: boolean): string;
    tippen(treffer: Array<string>, jetztMs: number): Nullable<string>;
    get quelleOepnvFahrzeuge(): string;
    kurzinfo(schluessel: string, jetztMs: number): Nullable<string>;
    objektsuche(text: string, jetztMs: number): string;
    tippstelle(markierungId: string, lat: number, lon: number): string;
    trackerZeilen(id: string, statusJson: string, jetztMs: number): string;
    trackerZuordnungen(id: string): string;
    trackerKurzstand(id: string, jetztMs: number): string;
    trackerAktiv(id: string, jetztMs: number): boolean;
    trackerBefehlGueltig(id: string, text: string): boolean;
    trackerBefehlVorlage(id: string): string;
    trackerZustandHinweis(id: string): string;
    trackerBefehlHinweis(empfang: boolean): string;
    trackerNachrichtTitel(ts: number, richtung: string): string;
    trackerIntervalle(): Array<number>;
    trackerIntervallText(sekunden: number): string;
    verlaufBeginnen(schluessel: string, titel: string): Nullable<string>;
    verlaufZeitraeume(jetztMs: number, mitternachtMs: number): string;
    verlaufGeladen(antwort: string, titel: string, vonMs: number, bisMs: number, frei: boolean): void;
    verlaufBeenden(): void;
    verlaufZusammenfassung(): string;
    verlaufZeitraum(): string;
    verlaufGeoJson(): string;
    verlaufBei(anteil: number): Nullable<string>;
    verlaufStelle(lat: number, lon: number, toleranzMeter: number): Nullable<string>;
    verlaufRahmen(): Nullable<Array<number>>;
    get streckenTakte(): Array<number>;
    streckenTaktText(minuten: number): string;
    streckenStart(linie: string, lat: number, lon: number, mitOrt: boolean): number;
    strecke(linie: string, start: number, ende: number, abfahrtMs: number, takt: number, fahrzeug: boolean, strecke: boolean, halte: boolean, layerId: string, jetztMs: number): string;
    symbolFuerBild(bildname: string): Nullable<string>;
    fahrzeugBild(bildname: string): Nullable<Array<string>>;
}
export declare namespace WebLage {
    /** @deprecated $metadata$ is used for internal purposes, please don't use it in your code, because it can be removed at any moment */
    namespace $metadata$ {
        const constructor: abstract new () => WebLage;
    }
}