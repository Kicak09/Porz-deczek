import json, collections, sys
P=json.load(open(sys.argv[2] if len(sys.argv)>2 else "persony.json")); W=json.load(open(sys.argv[1]))
# Dopuszczalne alternatywy (plik ma sens w obu miejscach) — jawnie wypisane:
ALT={
 "Wyklad 5 - psychologia poznawcza.pdf":"STUDIA|WLASNY:Psychologia","Psychologia rozwoju - notatki.pdf":"STUDIA|WLASNY:Psychologia",
 "projekt-zespolowy-main/README.md":"APLIK|ZOSTAW","projekt-zespolowy-main/package.json":"APLIK|ZOSTAW","projekt-zespolowy-main/src/index.js":"APLIK|ZOSTAW",
 "Kodeks cywilny 2025.pdf":"STUDIA|WLASNY:Prawo","Kazusy prawo karne cw 6.docx":"STUDIA|WLASNY:Prawo","Prawo rzymskie - skrypt.pdf":"STUDIA|WLASNY:Prawo",
 "Wyklad prawo administracyjne 7.pdf":"STUDIA|WLASNY:Prawo","Potwierdzenie przelewu czynsz listopad.pdf":"DOK|WLASNY:Mieszkanie",
 "Faktura 11-2025 Kowalski.pdf":"DOK|WLASNY:Klienci","Anatomia Netter atlas.pdf":"BIBL|WLASNY:Medycyna",
}
ROLE2CAT={"studia":"STUDIA","praca":"PRACA","aplikacje":"APLIK","projekty":"PROJ","tworczosc":"TWORCZ","zabawy":"ZABAWY","biblioteka":"BIBL",
 "fotografia":"FOTO","dokumenty":"DOK","stare":"STARE","archiwum":"ARCH","inbox":"INBOX","przejrzenia":"INBOX","warsztaty":"WARSZTATY"}
tot=collections.Counter()
for name,p in P.items():
    w=W[name]; roles=w.get("role",{}); ops=w["ops"]
    root2cat={v:ROLE2CAT[k] for k,v in roles.items()}
    def cat(dst):
        top=dst.split("/")[0]
        c=root2cat.get(top)
        if c=="DOK" and "/Klucze" in dst: return "HASLA"
        if c=="FOTO" and "/Zrzuty" in dst: return "ZRZUT"
        return c or ("WLASNY:"+top)
    moved={o["src"]:o["dst"] for o in ops if o["status"]=="OK" and o["dst"] and o["dst"]!=o["src"]}
    c=collections.Counter(); bad=[]
    for f in p["pliki"]:
        s=f["s"]; exp=ALT.get(s,f["e"]).split("|")
        dst=None
        for src,d in moved.items():
            if s==src or s.startswith(src+"/"): dst=d+s[len(src):]; break
        got="ZOSTAW" if dst is None else cat(dst)
        if got=="INBOX" and "INBOX" not in exp: kind="w_inbox"
        elif any(got==e or (e.startswith("WLASNY:") and dst and dst.startswith(e[7:]+"/")) for e in exp):
            kind="trafnie" if got!="ZOSTAW" or exp!=["ZOSTAW"] else "zostaw_ok"
            if exp==["ZOSTAW"]: kind="zostaw_ok"
        elif exp==["ZOSTAW"]: kind="RUSZYL_FOLDER_UZYTK"
        elif dst is None: kind="nieruszony"
        else: kind="BLEDNIE"
        c[kind]+=1; tot[kind]+=1
        if kind not in ("trafnie","zostaw_ok"): bad.append((kind,s,"|".join(exp),dst))
    print("\n###",name,dict(c), "role:",{k:v for k,v in roles.items() if v!=dict()})
    for b in bad: print("  ",b)
n=sum(tot.values()); z=tot["zostaw_ok"]+tot["RUSZYL_FOLDER_UZYTK"]
print("\nRAZEM",dict(tot)); print(f"trafnie {tot['trafnie']}/{n-z} = {100*tot['trafnie']/(n-z):.0f}%  inbox {100*tot['w_inbox']/(n-z):.0f}%  błędnie {100*tot['BLEDNIE']/(n-z):.0f}%")
