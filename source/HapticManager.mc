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

    function initialize() {
        _canVibe = (Attention has :vibrate);
        _canTone = (Attention has :playTone);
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
            _alert = [new Attention.VibeProfile(100, 300),
                      new Attention.VibeProfile(0, 150),
                      new Attention.VibeProfile(100, 300)];
        }
    }

    function countdown() as Void { vibe(_short); tone(Attention.TONE_KEY); }
    function phaseEnd() as Void { vibe(_long); tone(Attention.TONE_START); }
    function validate() as Void { vibe(_short); }
    function tick() as Void { vibe(_tick); }
    function expire() as Void { vibe(_double); tone(Attention.TONE_LAP); }
    function resume() as Void { vibe(_long); tone(Attention.TONE_STOP); }
    function safety() as Void { vibe(_continuous); tone(Attention.TONE_ALARM); }
    function alert() as Void { vibe(_alert); tone(Attention.TONE_ALERT_LO); }

    private function vibe(p as Array<Attention.VibeProfile>?) as Void {
        if (_canVibe && p != null) { Attention.vibrate(p); }
    }

    private function tone(t as Attention.Tone) as Void {
        if (soundOn && _canTone) { Attention.playTone(t); }
    }
}
