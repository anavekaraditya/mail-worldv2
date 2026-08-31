"""Generate a cohesive procedural WAV pack for the Mailroom prototype."""
from pathlib import Path
import math, random, wave, struct

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "public/assets/audio"
OUT.mkdir(parents=True, exist_ok=True)
SR = 44100
random.seed(42)

def envelope(t, duration, attack=0.01, release=0.08):
    if t < attack: return t / attack
    if t > duration - release: return max(0.0, (duration - t) / release)
    return 1.0

def render(name, duration, fn, target=0.8):
    n = int(duration * SR)
    values = [max(-1.0, min(1.0, fn(i / SR))) for i in range(n)]
    peak = max(1e-6, max(abs(v) for v in values))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / peak * target * 32767)) for v in values))

def noise(): return random.uniform(-1, 1)
render("room-ambience", 12, lambda t: (0.09*noise() + 0.025*math.sin(2*math.pi*48*t) + 0.012*math.sin(2*math.pi*92*t))*(0.7+0.3*math.sin(2*math.pi*t/12)**2), .35)
render("door-open", 1.2, lambda t: (0.34*math.sin(2*math.pi*(180-90*t)*t)+0.12*noise())*envelope(t,1.2,.02,.35))
render("door-close", .8, lambda t: (0.28*math.sin(2*math.pi*120*t)*math.exp(-5*t)+.5*math.sin(2*math.pi*62*t)*math.exp(-18*t))*envelope(t,.8,.005,.22))
render("footstep-soft", .28, lambda t: (.5*noise()*math.exp(-24*t)+.22*math.sin(2*math.pi*78*t)*math.exp(-18*t))*envelope(t,.28,.002,.12), .55)
render("paper-shuffle", .65, lambda t: (.42*noise()*(1-t/.65)+.06*math.sin(2*math.pi*260*t))*envelope(t,.65,.01,.18), .5)
render("tray-drop", .48, lambda t: (.28*math.sin(2*math.pi*190*t)*math.exp(-10*t)+.22*math.sin(2*math.pi*75*t)*math.exp(-15*t))*envelope(t,.48,.002,.15))
render("mail-handoff", .9, lambda t: (.18*math.sin(2*math.pi*430*t)*math.exp(-2.8*t)+.1*math.sin(2*math.pi*650*t)*math.exp(-4*t))*envelope(t,.9,.01,.22), .55)
render("notification-soft", .65, lambda t: math.sin(2*math.pi*660*t)*envelope(t,.28,.01,.12) if t<.28 else .75*math.sin(2*math.pi*880*(t-.16))*envelope(t-.16,.48,.01,.18), .55)
render("urgent-alert", 1, lambda t: .35*math.sin(2*math.pi*520*t)*envelope(t,.22,.01,.08) + (.35*math.sin(2*math.pi*520*(t-.3))*envelope(t-.3,.22,.01,.08) if t>=.3 else 0), .6)
render("success-chime", .95, lambda t: math.sin(2*math.pi*523*t)*envelope(t,.42,.01,.18) + (math.sin(2*math.pi*659*(t-.16))*envelope(t-.16,.58,.01,.2) if t>=.16 else 0) + (math.sin(2*math.pi*784*(t-.32))*envelope(t-.32,.7,.01,.25) if t>=.32 else 0), .5)
render("panel-open", .24, lambda t: math.sin(2*math.pi*(240+320*t)*t)*envelope(t,.24,.01,.08), .35)
print(f"generated {len(list(OUT.glob('*.wav')))} WAV assets in {OUT}")
