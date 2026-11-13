import Toybox.Lang;
import Toybox.Sensor;

//! Compteur de foulées dédié aux blocs actifs.
//!
//! Source primaire : accéléromètre 25 Hz (Sensor.registerSensorDataListener),
//! détection de pics sur la magnitude L1 passée dans un passe-haut IIR entier,
//! seuil adaptatif + période réfractaire (280 ms => 214 ppm max).
//! Source de secours : intégration de Activity.Info.currentCadence à 1 Hz.
//!
//! Tout est en arithmétique entière, sans allocation dans le callback.
class StepCounter {

    var accelOk as Boolean = false;

    private var _model as CapniaModel;
    private var _mean16 as Number = 1000 * 16;  // moyenne glissante x16 (alpha = 1/16)
    private var _armed as Boolean = true;
    private var _since as Number = 100;         // échantillons depuis le dernier pas
    private var _peak as Number = 300;          // amplitude moyenne des pics (mg)
    private var _cadAcc as Number = 0;          // reliquat cadence (ppm * ms)

    private const REFRACTORY = 7;   // échantillons à 25 Hz
    private const MIN_THR = 120;    // mg

    function initialize(model as CapniaModel) {
        _model = model;
    }

    function reset() as Void {
        _mean16 = 1000 * 16; _armed = true; _since = 100; _peak = 300; _cadAcc = 0;
    }

    function start(preferAccel as Boolean) as Void {
        reset();
        accelOk = false;
        if (preferAccel && (Sensor has :registerSensorDataListener)) {
            try {
                Sensor.registerSensorDataListener(method(:onData), {
                    :period => 1,
                    :accelerometer => {:enabled => true, :sampleRate => 25}
                });
                accelOk = true;
            } catch (e) {
                accelOk = false;
            }
        }
    }

    function stop() as Void {
        if (accelOk) {
            Sensor.unregisterSensorDataListener();
            accelOk = false;
        }
    }

    function onData(data as Sensor.SensorData) as Void {
        var acc = data.accelerometerData;
        if (acc == null) { return; }
        var xs = acc.x;
        var ys = acc.y;
        var zs = acc.z;
        if (xs == null || ys == null || zs == null) { return; }
        var n = xs.size();
        for (var i = 0; i < n; i++) {
            processSample(xs[i], ys[i], zs[i]);
        }
    }

    //! Un échantillon accéléromètre (mg). Public pour les tests unitaires.
    function processSample(x as Number, y as Number, z as Number) as Void {
        if (x < 0) { x = -x; }
        if (y < 0) { y = -y; }
        if (z < 0) { z = -z; }
        var mag = x + y + z;
        _mean16 += mag - (_mean16 >> 4);
        var hp = mag - (_mean16 >> 4);
        _since += 1;
        var thr = _peak >> 1;
        if (thr < MIN_THR) { thr = MIN_THR; }
        if (_armed && hp > thr && _since >= REFRACTORY) {
            _model.stepTotal += 1;
            _armed = false;
            _since = 0;
            _peak = (_peak * 3 + hp) >> 2;
        } else if (hp < 0) {
            _armed = true;
        }
        if (_since > 50) { _peak = 300; }  // 2 s sans pas : on réinitialise le seuil
    }

    //! Appelé à 1 Hz par l'automate. Ne compte que si l'accéléromètre est indisponible.
    function onCadence(cadence as Number, dtMs as Number) as Void {
        if (accelOk || cadence <= 0) { return; }
        _cadAcc += cadence * dtMs;
        var s = _cadAcc / 60000;
        if (s > 0) {
            _model.stepTotal += s;
            _cadAcc -= s * 60000;
        }
    }
}
