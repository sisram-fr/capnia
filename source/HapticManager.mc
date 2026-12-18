import Toybox.Attention;
import Toybox.Lang;

//! Patterns de vibration pré-alloués une fois (aucune allocation au déclenchement).
//! Pensés pour être lus les yeux fermés :
//!   countdown  : impulsion courte (T-3, T-2, T-1)
//!   phaseEnd   : vibration longue (T-0)
//!   validate   : courte, 1ère contraction validée
//!   tick       : très brève (contractions suivantes, métronome 4:4)
//!   expire     : double courte -> expiration passive (début apnée FRC)
//!   resume     : longue -> reprise ventilatoire
//!   safety     : continue (~3 s) -> respirations de sécurité / disjoncteur FC
//!   alert      : double moyenne -> sortie de zone (FC, cadence)
//!   warn(30/20/10) : préavis avant une apnée, 3 / 2 / 1 impulsions et mélodies de plus
//!                    en plus aiguës, reconnaissables sans regarder la montre
//! Sons : mélodies dédiées (ToneProfile, API 3.1+), repli sur les tonalités système.
class HapticManager {

    var soundOn as Boolean = true;

    private var _canVibe as Boolean;
    private var _canTone as Boolean;
    private var _short as Array<Attention.VibeProfile>?;
    private var _long as Array<Attention.VibeProfile>?;
    private var _tick as Array<Attention.VibeProfile>?;
    private var _double as Array<Attention.VibeProfile>?;
    private var _continuous as Array<Attention.VibeProfile>?;
    private var _alert as Array<Attention.VibeProfile>?;
    private var _triple as Array<Attention.VibeProfile>?;
    private var _medium as Array<Attention.VibeProfile>?;
    private var _custom as Boolean = false;
    private var _mWarn30 as Array<Attention.ToneProfile>?;
    private var _mWarn20 as Array<Attention.ToneProfile>?;
    private var _mWarn10 as Array<Attention.ToneProfile>?;
    private var _mBeep as Array<Attention.ToneProfile>?;
    private var _mGo as Array<Attention.ToneProfile>?;

    function initialize() {
        _canVibe = (Attention has :vibrate);
        _canTone = (Attention has :playTone);
        _custom = _canTone && (Attention has :ToneProfile);
        if (_custom) {
            _mWarn30 = [new Attention.ToneProfile(523, 160), new Attention.ToneProfile(659, 160),
                        new Attention.ToneProfile(523, 160)];
            _mWarn20 = [new Attention.ToneProfile(659, 200), new Attention.ToneProfile(784, 200)];
            _mWarn10 = [new Attention.ToneProfile(988, 450)];
            _mBeep = [new Attention.ToneProfile(1319, 110)];
            _mGo = [new Attention.ToneProfile(1760, 700)];
        }
        if (_canVibe) {
            _short = [new Attention.VibeProfile(100, 120)];
            _long = [new Attention.VibeProfile(100, 900)];
            _tick = [new Attention.VibeProfile(60, 45)];
            _double = [new Attention.VibeProfile(100, 140),
                       new Attention.VibeProfile(0, 140),
                       new Attention.VibeProfile(100, 140)];
            _continuous = [new Attention.VibeProfile(100, 1000),
                           new Attention.VibeProfile(100, 1000),
                           new Attention.VibeProfile(100, 1000)];
            _triple = [new Attention.VibeProfile(100, 140), new Attention.VibeProfile(0, 140),
                       new Attention.VibeProfile(100, 140), new Attention.VibeProfile(0, 140),
                       new Attention.VibeProfile(100, 140)];
            _medium = [new Attention.VibeProfile(100, 450)];
            _alert = [new Attention.VibeProfile(100, 300),
                      new Attention.VibeProfile(0, 150),
                      new Attention.VibeProfile(100, 300)];
        }
    }

    function countdown() as Void { vibe(_short); melody(_mBeep, Attention.TONE_KEY); }
    function phaseEnd() as Void { vibe(_long); melody(_mGo, Attention.TONE_START); }

    //! Préavis avant apnée : sec = 30, 20 ou 10.
    function warn(sec as Number) as Void {
        if (sec >= 30) { vibe(_triple); melody(_mWarn30, Attention.TONE_ALERT_LO); }
        else if (sec >= 20) { vibe(_double); melody(_mWarn20, Attention.TONE_INTERVAL_ALERT); }
        else { vibe(_medium); melody(_mWarn10, Attention.TONE_ALERT_HI); }
    }
    function validate() as Void { vibe(_short); }
    function tick() as Void { vibe(_tick); }
    function expire() as Void { vibe(_double); tone(Attention.TONE_LAP); }
    function resume() as Void { vibe(_long); tone(Attention.TONE_STOP); }
    function safety() as Void { vibe(_continuous); tone(Attention.TONE_ALARM); }
    function alert() as Void { vibe(_alert); tone(Attention.TONE_ALERT_LO); }

    private function vibe(p as Array<Attention.VibeProfile>?) as Void {
        if (_canVibe && p != null) { Attention.vibrate(p); }
    }

    private function melody(m as Array<Attention.ToneProfile>?, fallback as Attention.Tone) as Void {
        if (!soundOn || !_canTone) { return; }
        if (_custom && m != null) {
            Attention.playTone({:toneProfile => m});
        } else {
            Attention.playTone(fallback);
        }
    }

    private function tone(t as Attention.Tone) as Void {
        if (soundOn && _canTone) { Attention.playTone(t); }
    }
}
