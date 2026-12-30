"""Draws MeFirst's windows from the addon's own frames (positions, sizes, colours), to look for overlaps without the game.
python3 tests/render.py <out folder>"""
import sys, pathlib, re
from PIL import Image, ImageDraw, ImageFont, ImageChops
from lupa.lua51 import LuaRuntime
root = pathlib.Path(__file__).resolve().parent.parent
out = pathlib.Path(sys.argv[1]); out.mkdir(exist_ok=True)
S = 2
def font(sz): return ImageFont.truetype("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf", int(round(sz * S)))
fonts = {}
def F(sz): return fonts.setdefault(sz, font(sz))
def plain(t): return re.sub(r"\|c[0-9a-fA-F]{8}|\|r|\|H.*?\|h|\|h", "", t or "")
def tw(t, sz): return F(sz).getlength(t) / S
def wrap(t, sz, w):
    res = []
    for para in plain(t).split("\n"):
        cur = ""
        for word in para.split(" "):
            n = (cur + " " + word).strip()
            if cur and tw(n, sz) > w: res.append(cur); cur = word
            else: cur = n
        res.append(cur)
    return res
L = LuaRuntime(unpack_returned_tuples=True)
g = L.globals(); g.ADDON_DIR = str(root / "MeFirst")
g.py_width = lambda t, s: max([tw(x, s) for x in plain(t).split("\n")])
g.py_height = lambda t, s, w, sp: len(wrap(t, s, w or 1e9)) * (s * 1.2 + (sp or 0))
L.execute((root / "tests/wowmock.lua").read_text())
L.execute(r'''
local W = getmetatable(UIParent)
W.SetSize = function(s,w,h) s._w,s._h = w,h end
W.SetWidth = function(s,w) s._w = w end
W.SetHeight = function(s,h) s._h = h end
W.ClearAllPoints = function(s) s._pts = {} end
W.SetAllPoints = function(s,o) s._pts = {{"TOPLEFT",o or s._parent,"TOPLEFT",0,0},{"BOTTOMRIGHT",o or s._parent,"BOTTOMRIGHT",0,0}} end
W.SetPoint = function(s,p,a,b,c,d)
  local rel,rp,x,y = s._parent,p,0,0
  if type(a)=="number" then x,y=a,b or 0 elseif type(a)=="table" then rel=a rp=type(b)=="string" and b or p if type(b)=="number" then x,y=b,c or 0 else x,y=c or 0,d or 0 end end
  s._pts = s._pts or {} for i,q in ipairs(s._pts) do if q[1]==p then s._pts[i]={p,rel,rp,x,y} s._lastPoint={p,rel,rp,x,y} return end end
  s._pts[#s._pts+1]={p,rel,rp,x,y} s._lastPoint={p,rel,rp,x,y}
end
W.SetFont = function(s,f,z) s._size=z if s._kind=="EditBox" then s._size=nil end end
W.SetText = function(s,t) s._text=t if s._fs then s._fs._text=t end end
W.GetStringWidth = function(s) return py_width(s._text or "", s._size or 13) end
W.GetStringHeight = function(s) return py_height(s._text or "", s._size or 13, s._w, s._sp) end
W.SetSpacing = function(s,v) s._sp=v end
W.SetWordWrap = function(s,v) s._nowrap = not v end
W.SetJustifyH = function(s,v) s._jh=v end
W.SetTextColor = function(s,r,g,b) s._col={r,g,b} end
W.SetVertexColor = function(s,r,g,b,a) s._col={r,g,b,a or 1} end
W.SetTexture = function(s,t) s._tex=t end
W.SetTexCoord = function(s,...) s._uv={...} end
W.SetFontString = function(s,f) s._fs=f f._text=s._text end
W.SetScrollChild = function(s,c) c._sc=true c._pts={{"TOPLEFT",s,"TOPLEFT",0,0}} end
W.SetVerticalScroll = function(s,v) s._scroll=v end
W.GetVerticalScroll = function(s) return s._scroll or 0 end
W.CreateTexture = (function(old) return function(s,n,layer,_,sub) local t=old(s) t._tk=true t._layer=layer or "ARTWORK" t._sub=sub or 0 return t end end)(W.CreateTexture)
W.CreateFontString = (function(old) return function(s,n,layer) local t=old(s) t._layer=layer or "OVERLAY" t._sub=0 return t end end)(W.CreateFontString)
W.GetHeight=function(s) if s._geom then return s._geom.h end return s._h or (s._isHost and 440) end
STANDARD_TEXT_FONT="x"
''')
L.execute(r'''
ns={} for line in io.lines(ADDON_DIR.."/MeFirst.toc") do if line:match("%.lua%s*$") then assert(loadfile(ADDON_DIR.."/"..line:gsub("%s+$","")))("MeFirst",ns) end end
AH=M and M.AH or AH
MeFirstDB={whisperTarget='Saphira Oakhallow',setupDone=true,guideSeen=true,setupOffered=true,animate=false,spamGuard=true,collapsed=false}
M.fire("ADDON_LOADED","MeFirst") M.fire("PLAYER_LOGIN")
M.geom(AuctionHouseFrame,40,640,800,560)
function run() for _=1,60 do M.advance(1) end end
''')
L.execute(r'''
ns.db.spamGuard=false
TL={86000,2400,7600,171000,41000}
local function it(id,name,p,q) local k=AH.item(id,"commodity",name) AH.post(k,p,true,q or 10) AH.items[ns.KeyStr(k)].auctions[1].left=TL[id] return k end
A=it(1,"Precision Arrow",21) B=it(2,"Thorium Bar",18500) C1=it(3,"Runecloth",450) D=it(4,"Gold Ore",1200) E=it(5,"Mooncloth Robe of the Eagle",980)
M.openAH() run() AH.post(A,20,"Zug Ashby",7) AH.post(B,17900,"Karl Felgrin",30) M.giveBag(A,40) ns.StartScan(true) run()
ns.db.spamGuard=true
''')
g2 = L.eval("getmetatable(UIParent)")
UIP = g.UIParent; AHF = g.AuctionHouseFrame
ident = L.eval("(function() local n = 0 return function(t) if not rawget(t, '_id') then n = n + 1 rawset(t, '_id', n) end return t._id end end)()")
UI_ID, AH_ID = ident(UIP), ident(AHF)
def rect(f, memo):
    h = ident(f)
    if h in memo: return memo[h]
    if h == UI_ID: return (0, 0, 1920, 1080)
    if h == AH_ID: return (40, 1080 - 640, 840, 1080 - 80)
    memo[h] = None
    w, hh = f._w, f._h
    if f._size:
        if not w: w = g.py_width(f._text or "", f._size)
        if not hh: hh = f._size * 1.2 if f._nowrap else g.py_height(f._text or "", f._size, f._w, f._sp)
    x = {}; y = {}
    pts = f._pts
    if pts:
        for q in pts.values():
            r = rect(q[2], memo) if q[2] else None
            if not r: continue
            rl, rt, rr, rb = r
            sc = (q[2]._scroll or 0) if f._sc else 0
            def at(p):
                return ((rl if "LEFT" in p else rr if "RIGHT" in p else (rl + rr) / 2), (rt if "TOP" in p else rb if "BOTTOM" in p else (rt + rb) / 2))
            ax, ay = at(q[3]); ax += q[4]; ay -= q[5]; ay -= sc
            p = q[1]
            x["l" if "LEFT" in p else "r" if "RIGHT" in p else "c"] = ax
            y["t" if "TOP" in p else "b" if "BOTTOM" in p else "c"] = ay
    if not x or not y: return None
    def solve(a, lo, hi, size):
        if lo in a and hi in a: return a[lo], a[hi]
        size = size or 0
        if lo in a: return a[lo], a[lo] + size
        if hi in a: return a[hi] - size, a[hi]
        return a["c"] - size / 2, a["c"] + size / 2
    if f._size and "l" in x and "r" in x: pass
    l, r = solve(x, "l", "r", w); t, b = solve(y, "t", "b", hh)
    memo[h] = (l, t, r, b); return memo[h]
LAY = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3}
media = {}
def tex(n):
    if n not in media: media[n] = Image.open(root / "MeFirst/Media" / (n + ".tga")).convert("RGBA")
    return media[n]
problems = []
def shoot(name, box, roots):
    X0, Y0, X1, Y1 = box
    im = Image.new("RGBA", (int((X1 - X0) * S), int((Y1 - Y0) * S)), (74, 47, 28, 255))
    d = ImageDraw.Draw(im); d.rectangle([(40 - X0) * S, (440 - Y0) * S, (840 - X0) * S, (1000 - Y0) * S], fill=(20, 17, 15, 255))
    memo = {}; ops = []
    def walk(f, depth, clip, order):
        if f._shown is False: return
        if f._kind == "ScrollFrame": 
            r = rect(f, memo); clip = r if r else clip
        if f._name in ("MeFirstHolder", "MeFirstTab"): clip = rect(f, memo) or clip
        if f._tk or f._size:
            ops.append((depth, LAY.get(f._layer, 2), f._sub or 0, len(ops), f, clip)); return
        ch = f._children
        if f._kind == "EditBox" and f._text: L.eval("function(e) if not e._ft then e._ft=e:CreateFontString() e._ft._size=13 e._ft:SetPoint('LEFT',8,0) end e._ft._text=e._text end")(f); ch = f._children
        if ch:
            for c in list(ch.values()): walk(c, depth + (0 if (c._tk or c._size) else 1), clip, order)
    for r in roots: walk(r, 0, (0, 0, 1920, 1080), 0)
    ops.sort(key=lambda o: o[:4])
    for dep, _, _, _, f, clip in ops:
        r = rect(f, memo)
        if not r: continue
        l, t, rr, b = [v for v in r]
        layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
        px = [round((l - X0) * S), round((t - Y0) * S), round((rr - X0) * S), round((b - Y0) * S)]
        col = tuple(int(255 * c) for c in list(f._col.values())[:3]) if f._col else (255, 255, 255)
        if f._size:
            txt = f._text or ""
            if not txt: continue
            sz = f._size; ld = ImageDraw.Draw(layer)
            lines = plain(txt).split("\n") if f._nowrap or not f._w and not (rr - l > 0 and len(f._pts) > 1) else wrap(txt, sz, rr - l)
            y = t
            for ln in lines:
                w = tw(ln, sz)
                if f._nowrap and w > rr - l + 1 and (rr - l) > 0:
                    problems.append((name, "cut: " + ln[:60], round(w - (rr - l))))
                    while ln and tw(ln + "...", sz) > rr - l: ln = ln[:-1]
                    ln += "..."; w = tw(ln, sz)
                xx = l if f._jh in (None, "LEFT") else (rr - w if f._jh == "RIGHT" else (l + rr - w) / 2)
                m = re.match(r"^\|cff([0-9a-fA-F]{6})", txt)
                c = tuple(int(m.group(1)[i:i + 2], 16) for i in (0, 2, 4)) if m else col
                ld.text(((xx - X0) * S, (y - Y0) * S), ln, font=F(sz), fill=c + (255,)); y += sz * 1.2 + (f._sp or 0)
        else:
            if px[2] <= px[0] or px[3] <= px[1]: continue
            a = int(255 * (list(f._col.values())[3] if f._col and len(f._col) > 3 else 1) * (f._alpha or 1))
            tx = f._tex or ""
            if "MeFirst" in tx:
                src = tex(tx.split("\\")[-1]); W_, H_ = src.size
                uv = list(f._uv.values()) if f._uv else [0, 1, 0, 1]
                u = sorted(uv[:2]); v = sorted(uv[2:4])
                src = src.crop((round(u[0] * W_), round(v[0] * H_), round(u[1] * W_), round(v[1] * H_)))
                if uv[0] > uv[1]: src = src.transpose(Image.FLIP_LEFT_RIGHT)
                if uv[2] > uv[3]: src = src.transpose(Image.FLIP_TOP_BOTTOM)
                src = src.resize((px[2] - px[0], px[3] - px[1]), Image.LANCZOS)
                tint = Image.new("RGBA", src.size, col + (255,)); tint.putalpha(src.getchannel("A").point(lambda q: q * a // 255))
                layer.paste(tint, (px[0], px[1]))
            else:
                if "Icons" in tx: col = (110, 90, 60)
                ImageDraw.Draw(layer).rectangle([px[0], px[1], px[2] - 1, px[3] - 1], fill=col + (a,))
        mask = Image.new("L", im.size, 0)
        ImageDraw.Draw(mask).rectangle([(clip[0] - X0) * S, (clip[1] - Y0) * S, (clip[2] - X0) * S, (clip[3] - Y0) * S], fill=255)
        layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
        im.alpha_composite(layer)
    im.convert("RGB").save(out / (name + ".png"))
box = (800, 420, 1330, 1020)
L.execute("host=nil for _,f in ipairs(ns.main._children) do if f._kind=='ScrollFrame' then f._isHost=true host=f end end")
for page, pre in [("auctions", ""), ("alerts", ""), ("alerts2", "ns.GoTo('alerts') ns.Scroll(9999)"), ("people", "ns.AddAlt('Zug Ironhide')"), ("settings", ""), ("guide", ""),
                  ("topic", "ns.ShowGuide(#ns.DOCS)"), ("repost", "ns.ShowRepost(ns.KeyStr(A))"), ("cancel", "ns.ShowRepost(ns.KeyStr(B))"), ("changed", "ns.ShowRepost(ns.KeyStr(A)) M.needsConfirm=true ns.repost.action:Click() M.needsConfirm=nil"), ("note", "ns.repost.confirm.price=1 ns.repost:Refresh()")]:
    if page in ("auctions", "alerts", "people", "settings", "guide"): L.execute(f"ns.ShowMain('{page}')")
    L.execute(pre + (" ns.UpdateOptions(true)" if pre and page == "people" else ""))
    shoot(page, box, [g.MeFirstHolder, g.MeFirstTab])
L.execute("ns.CloseMain(true)"); shoot("tucked", box, [g.MeFirstHolder, g.MeFirstTab])
# the tab on every side; stand-ins for the auction house's own tabs
L.execute("""
local function hang(x, w, t) local f = CreateFrame("Frame", "AHT"..x, AuctionHouseFrame) M.geom(f, x, 82, w, 32) f:SetSize(w,32) f:SetPoint("TOPLEFT", AuctionHouseFrame, "BOTTOMLEFT", x-40, 2)
  ns.T.Fill(f, {0.1,0.1,0.1}):SetAllPoints() local s = ns.T.Text(f, 12, "dim") s:SetPoint("CENTER") s:SetText(t) end
hang(60,80,"Buy") hang(140,80,"Sell") hang(220,100,"Auctions") hang(324,100,"Upgrades")
""")
full = (0, 380, 1300, 1080)
for e, at in [("left", 100), ("bottom", 100), ("top", 300), ("right", 300)]:
    L.execute(f"ns.db.tabSpot={{edge='{e}',at={at}}} ns.PlaceMain()")
    rs = [g.MeFirstHolder, g.MeFirstTab, g.AHT60, g.AHT140, g.AHT220, g.AHT324]
    L.execute("ns.CloseMain(true)"); shoot("tab_" + e, full, rs)
    L.execute("ns.ShowMain()"); shoot("open_" + e, full, rs)
L.execute("""for k in pairs(ns.owned) do if (ns.status[k] and ns.status[k].ahead or 0) > 0 then ns.db.muted = { [k] = true } MUTED = k break end end ns.GoTo('auctions') ns.ShowMain('auctions') ns.UpdateMain()""")
shoot("muted", full, [g.MeFirstHolder, g.MeFirstTab])
L.execute("ns.ShowRepost(MUTED)"); shoot("muted_page", full, [g.MeFirstHolder, g.MeFirstTab])
L.execute("ns.db.muted = nil")
for i in range(1, 11):
    L.execute(f"ns.ShowSetup({i})"); shoot(f"setup{i}", (670, 250, 1250, 830), [g.MeFirstSetup])
L.execute("ns.ShowSetup(2) S2=ns.setup")
for p in problems: print(p)
