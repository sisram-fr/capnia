import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

const COL_VENT = 0x0055FF;      // bleu
const COL_EASY = 0x00AA00;      // vert
const COL_STRUGGLE = 0xDD0000;  // rouge
const COL_RECOV = 0xFFAA00;     // ambre
const COL_NEUTRAL = 0x555555;
const COL_HR = 0xFF3333;        // FC : cœur + courbe (même couleur)
const COL_SPO2 = 0x00AAFF;      // SpO2 : poumons + valeur
const COL_REF = 0x555555;

//! Rendu 3 segments verticaux : en-tête 20 % / centre 55 % / pied 25 %.
//! onUpdate() n'alloue rien : il ne lit que des primitives et des chaînes
//! pré-formatées par l'automate. Toute la géométrie est calculée dans onLayout().
const ICON_GAP = 3;

class CapniaView extends WatchUi.View {

    private var _model as CapniaModel;
    private var _machine as CapniaStateMachine;
    private var _engine as ProtocolEngine;

    private var _w as Number = 0;
    private var _h as Number = 0;
    private var _cx as Number = 0;
    private var _hH as Number = 0;       // hauteur en-tête
    private var _cTop as Number = 0;
    private var _cH as Number = 0;
    private var _fTop as Number = 0;
    private var _fH as Number = 0;
    private var _timerFont as Graphics.FontDefinition = Graphics.FONT_NUMBER_MEDIUM;

    // positions pré-calculées
    private var _yHeader as Number = 0;
    private var _yLabel as Number = 0;
    private var _yTimer as Number = 0;
    private var _ySub as Number = 0;
    private var _yFoot as Number = 0;
    private var _xLeft as Number = 0;
    private var _xRight as Number = 0;
    private var _spX0 as Number = 0;
    private var _spX1 as Number = 0;
    private var _spY0 as Number = 0;
    private var _spY1 as Number = 0;
    private var _triH as Number = 0;
    private var _footHalf as Number = 0; // demi-corde de l'écran rond à hauteur du pied

    // noms de phase localisés + police d'en-tête choisie pour tenir dans la corde de l'écran rond
    private var _phaseNames as Array<String> = [] as Array<String>;
    private var _phaseFonts as Array<Graphics.FontDefinition> = [] as Array<Graphics.FontDefinition>;
    private var _headerChord as Number = 0;
    private var _hdrCx as Number = 0;       // centre de l'en-tête (décalé si sous-écran)
    private var _mono as Boolean = false;   // écran monochrome (Descent G1)
    private var _hasSub as Boolean = false; // sous-écran circulaire (Descent G1)
    private var _subCx as Number = 0;
    private var _subCy as Number = 0;
    private var _subR as Number = 0;
    private var _sumFont as Graphics.FontDefinition = Graphics.FONT_TINY;
    private const PHASE_COLORS = [COL_NEUTRAL, COL_VENT, COL_EASY, COL_STRUGGLE, COL_RECOV, COL_NEUTRAL];
    // texte noir sur fonds clairs (vert / ambre), blanc sinon
    private const PHASE_TEXT = [Graphics.COLOR_WHITE, Graphics.COLOR_WHITE, Graphics.COLOR_BLACK,
                                Graphics.COLOR_WHITE, Graphics.COLOR_BLACK, Graphics.COLOR_WHITE];

    function initialize(model as CapniaModel, machine as CapniaStateMachine, engine as ProtocolEngine) {
        View.initialize();
        _model = model;
        _machine = machine;
        _engine = engine;
    }

    function onLayout(dc as Graphics.Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        _cx = _w / 2;
        _hH = _h * 20 / 100;
        _cTop = _hH;
        _cH = _h * 55 / 100;
        _fTop = _cTop + _cH;
        _fH = _h - _fTop;

        // Typographie monumentale si elle tient, sinon repli.
        _timerFont = Graphics.FONT_NUMBER_HOT;
        if (dc.getFontHeight(Graphics.FONT_NUMBER_HOT) > _cH * 62 / 100
                || dc.getTextWidthInPixels("88:88", Graphics.FONT_NUMBER_HOT) > _w * 80 / 100) {
            _timerFont = Graphics.FONT_NUMBER_MEDIUM;
        }

        _yHeader = _hH * 62 / 100;
        _yLabel = _cTop + _cH * 12 / 100;
        _yTimer = _cTop + _cH * 50 / 100;
        _ySub = _cTop + _cH * 88 / 100;
        _yFoot = _fTop + _fH * 24 / 100;
        _xLeft = _w * 31 / 100;
        _xRight = _w * 69 / 100;
        _spX0 = _w * 29 / 100;
        _spX1 = _w * 71 / 100;
        _spY0 = _fTop + _fH * 48 / 100;
        _spY1 = _fTop + _fH * 78 / 100;
        _triH = dc.getFontHeight(Graphics.FONT_SMALL) * 45 / 100;
        // largeur utile du pied : corde de l'écran rond à hauteur du texte (bas des glyphes)
        var fr = _w / 2;
        var fdy = _yFoot + dc.getFontHeight(Graphics.FONT_SMALL) / 3 - _h / 2;
        _footHalf = (fr * fr > fdy * fdy) ? Math.sqrt((fr * fr - fdy * fdy).toFloat()).toNumber() : fr;
        // récapitulatif : 6 lignes entre l'en-tête et 92 % de la hauteur
        var sumStep = (_h * 90 / 100 - _hH - _h * 3 / 100) / SUMMARY_LINES;
        _sumFont = dc.getFontHeight(Graphics.FONT_TINY) <= sumStep + 2 ? Graphics.FONT_TINY : Graphics.FONT_XTINY;

        // largeur utile au niveau du haut du texte d'en-tête (écran rond)
        var r = _w / 2;
        var yTop = _yHeader - dc.getFontHeight(Graphics.FONT_SMALL) / 2;
        var dy = r - yTop;
        _headerChord = (2.0 * Math.sqrt((r * r - dy * dy).toFloat())).toNumber() - 8;

        // Sous-écran circulaire (Descent G1 / type Instinct) : en-tête et libellé à sa gauche
        _mono = isMonoDisplay();
        _hdrCx = _cx;
        if (WatchUi has :getSubscreen) {
            var sub = WatchUi.getSubscreen();
            if (sub != null && sub.x != null) {
                var sx = sub.x as Number;
                if (sx > _w / 3) {
                    // marge gauche : coins coupés de l'écran
                    _hasSub = true;
                    _hdrCx = (sx + 12) / 2;
                    if (_headerChord > sx - 20) { _headerChord = sx - 20; }
                    _subCx = sx + (sub.width as Number) / 2;
                    _subCy = (sub.y as Number) + (sub.height as Number) / 2;
                    _subR = (sub.width as Number) / 2 + 1;
                }
            }
        }
        _phaseNames = ["CAPNIA", tx(T_PH_VENT), tx(T_PH_EASY), tx(T_PH_STRUGGLE), tx(T_PH_RECOV),
                       tx(T_PH_SUMMARY)] as Array<String>;
        _phaseFonts = new Array<Graphics.FontDefinition>[_phaseNames.size()];
        for (var i = 0; i < _phaseNames.size(); i++) {
            _phaseFonts[i] = headerFont(dc, _phaseNames[i]);
            if (_hasSub) { _phaseNames[i] = fitText(dc, _phaseNames[i], _phaseFonts[i], _headerChord); }
        }
        if (_hasSub) {
            // petits écrans à polices fixes : libellés de segment tronqués une fois pour toutes
            var labels = _engine.LABELS;
            for (var i = 0; i < labels.size(); i++) {
                labels[i] = fitText(dc, labels[i], Graphics.FONT_XTINY, _headerChord);
            }
        }
    }

    //! Tronque avec "." jusqu'à tenir dans maxW (appelé seulement dans onLayout).
    private function fitText(dc as Graphics.Dc, s as String, font as Graphics.FontDefinition,
                             maxW as Number) as String {
        if (dc.getTextWidthInPixels(s, font) <= maxW) { return s; }
        var n = s.length() - 1;
        while (n > 2 && dc.getTextWidthInPixels(s.substring(0, n) + ".", font) > maxW) { n -= 1; }
        return s.substring(0, n) + ".";
    }

    //! FONT_SMALL si le texte tient, sinon une taille en dessous. Sans allocation.
    private function headerFont(dc as Graphics.Dc, s as String) as Graphics.FontDefinition {
        if (dc.getTextWidthInPixels(s, Graphics.FONT_SMALL) <= _headerChord) { return Graphics.FONT_SMALL; }
        if (dc.getTextWidthInPixels(s, Graphics.FONT_TINY) <= _headerChord) { return Graphics.FONT_TINY; }
        return Graphics.FONT_XTINY;
    }

    //! Bandeau d'en-tête. En monochrome : bandeau blanc / texte noir (contraste maximal).
    private function drawHeader(dc as Graphics.Dc, bg as Number, fg as Number,
                                font as Graphics.FontDefinition, text as String) as Void {
        if (_mono) { bg = Graphics.COLOR_WHITE; fg = Graphics.COLOR_BLACK; }
        dc.setColor(bg, bg);
        dc.fillRectangle(0, 0, _w, _hH);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_hdrCx, _yHeader, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    //! Sous-écran circulaire : fond noir + texte court (n° de bloc / page).
    private function drawSubscreen(dc as Graphics.Dc, text as String) as Void {
        if (!_hasSub) { return; }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillCircle(_subCx, _subCy, _subR);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_subCx, _subCy, Graphics.FONT_SMALL, text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var st = _machine.state;
        if (st == STATE_IDLE) {
            drawIdle(dc);
        } else if (st == STATE_SUMMARY) {
            drawSummary(dc);
        } else {
            drawSession(dc, st);
        }
    }

    // ------------------------------------------------------------------ Séance
    private function drawSession(dc as Graphics.Dc, st as Number) as Void {
        var m = _model;
        var paused = _machine.paused;

        // En-tête : phase sur fond coloré
        drawHeader(dc, paused ? COL_NEUTRAL : PHASE_COLORS[st] as Number,
                   paused ? Graphics.COLOR_WHITE : PHASE_TEXT[st] as Number,
                   paused ? Graphics.FONT_SMALL : _phaseFonts[st],
                   paused ? tx(T_PAUSE) : _phaseNames[st]);

        // Centre : libellé, chrono monumental, contractions / progression
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_hdrCx, _yLabel, Graphics.FONT_XTINY, _hasSub ? m.strLabelName : m.strLabel,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        drawSubscreen(dc, m.strBlock);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTimer, _timerFont, m.strTimer,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(st == STATE_RETENTION_STRUGGLE && !_mono ? COL_STRUGGLE : Graphics.COLOR_LT_GRAY,
                    Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _ySub, st == STATE_RETENTION_STRUGGLE ? Graphics.FONT_MEDIUM : Graphics.FONT_TINY,
                    m.strSub, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Séparateur
        dc.setColor(COL_REF, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(_w * 15 / 100, _fTop, _w * 85 / 100, _fTop);

        // Pied : FC instantanée (+ SpO2) + ΔFC / pas / cadence / allure
        var hrCol = m.leftAlert && !_mono ? COL_STRUGGLE : Graphics.COLOR_WHITE;
        if (m.strSpo2.length() > 0) {
            drawFootRow(dc, hrCol);
            drawSparkline(dc);
            return;
        }
        var ic = iconSize(Graphics.FONT_SMALL);
        var lw = dc.getTextWidthInPixels(m.strLeft, Graphics.FONT_SMALL);
        var lx = _xLeft - (ic + ICON_GAP + lw) / 2;
        drawHeart(dc, lx, _yFoot, ic);
        dc.setColor(hrCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lx + ic + ICON_GAP, _yFoot, Graphics.FONT_SMALL, m.strLeft,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_xRight, _yFoot, Graphics.FONT_SMALL, m.strRight,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (m.rightIsDelta) {
            // glyphe Δ dessiné (absent des polices système)
            var tw = dc.getTextWidthInPixels(m.strRight, Graphics.FONT_SMALL);
            var bx = _xRight - tw / 2 - 4 - _triH;
            var by = _yFoot + _triH / 2;
            dc.drawLine(bx, by, bx + _triH, by);
            dc.drawLine(bx, by, bx + _triH / 2, by - _triH);
            dc.drawLine(bx + _triH / 2, by - _triH, bx + _triH, by);
        }

        drawSparkline(dc);
    }

    // ------------------------------------------------------------------ Icônes vectorielles
    //! Côté de l'icône : proportionnel à la police (net sur 176 à 454 px, pas de bitmap).
    private function iconSize(font as Graphics.FontDefinition) as Number {
        var s = Graphics.getFontHeight(font) * 50 / 100;
        return s < 7 ? 7 : s;
    }

    //! Cœur (FC) : deux lobes + pointe, dans un carré de côté s centré verticalement sur cy.
    private function drawHeart(dc as Graphics.Dc, x as Number, cy as Number, s as Number) as Void {
        var top = cy - s / 2;
        var r = s / 4 + 1;
        dc.setColor(_mono ? Graphics.COLOR_WHITE : COL_HR, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x + s / 4, top + r, r);
        dc.fillCircle(x + s - s / 4, top + r, r);
        dc.fillPolygon([[x - 1, top + r + 1], [x + s + 1, top + r + 1], [x + s / 2, top + s]]);
    }

    //! Poumons (SpO2) : trachée + deux lobes. (Une goutte évoquait l'eau, pas l'oxygène.)
    private function drawLungs(dc as Graphics.Dc, x as Number, cy as Number, s as Number) as Void {
        var top = cy - s / 2;
        var cx = x + s / 2;
        var lw = s * 22 / 100;                 // demi-largeur d'un lobe
        var lh = s * 36 / 100;                 // demi-hauteur d'un lobe
        var ly = top + s - lh;                 // centre vertical des lobes
        var gap = s / 10 + 1;                  // demi-écart entre les lobes
        dc.setColor(_mono ? Graphics.COLOR_WHITE : COL_SPO2, Graphics.COLOR_TRANSPARENT);
        dc.fillEllipse(cx - gap - lw, ly, lw, lh);
        dc.fillEllipse(cx + gap + lw, ly, lw, lh);
        var pw = s / 8 < 1 ? 1 : s / 8;
        dc.setPenWidth(pw);
        dc.drawLine(cx, top - 1, cx, ly - lh / 2);                 // trachée
        dc.drawLine(cx, ly - lh / 2, cx - gap - lw / 2, ly - lh / 3); // bronches
        dc.drawLine(cx, ly - lh / 2, cx + gap + lw / 2, ly - lh / 3);
        dc.setPenWidth(1);
    }

    //! Pied à 3 colonnes « ♥72   (poumons)97%   Δ12 » sur la corde utile de l'écran rond.
    //! Polices réduites par paliers jusqu'à ce que la rangée tienne.
    private function drawFootRow(dc as Graphics.Dc, hrCol as Number) as Void {
        var m = _model;
        var avail = 2 * _footHalf - 12;
        var minGap = 6;
        var hrF = Graphics.FONT_SMALL;
        var oxF = Graphics.FONT_TINY;
        var rF = Graphics.FONT_SMALL;
        var hw = 0; var ow = 0; var rw = 0; var tri = 0; var hi = 0; var oi = 0;
        for (var lvl = 0; lvl < 4; lvl++) {
            if (lvl == 1) { oxF = Graphics.FONT_XTINY; }
            else if (lvl == 2) { hrF = Graphics.FONT_TINY; rF = Graphics.FONT_TINY; }
            else if (lvl == 3) { hrF = Graphics.FONT_XTINY; rF = Graphics.FONT_XTINY; }
            tri = m.rightIsDelta ? dc.getFontHeight(rF) * 45 / 100 : 0;
            hi = iconSize(hrF);
            oi = iconSize(oxF);
            hw = hi + ICON_GAP + dc.getTextWidthInPixels(m.strLeft, hrF);
            ow = oi + ICON_GAP + dc.getTextWidthInPixels(m.strSpo2, oxF);
            rw = dc.getTextWidthInPixels(m.strRight, rF) + (tri > 0 ? tri + 4 : 0);
            if (hw + ow + rw + 2 * minGap <= avail) { break; }
        }
        var gap = (avail - hw - ow - rw) / 2;
        var maxGap = _w * 7 / 100;      // grands écrans : rangée resserrée au centre
        if (gap > maxGap) { gap = maxGap; }
        if (gap < 2) { gap = 2; }
        var x = _cx - (hw + ow + rw + 2 * gap) / 2;
        var j = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

        drawHeart(dc, x, _yFoot, hi);
        dc.setColor(hrCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + hi + ICON_GAP, _yFoot, hrF, m.strLeft, j);
        x += hw + gap;
        drawLungs(dc, x, _yFoot, oi);
        dc.setColor(_mono ? Graphics.COLOR_WHITE : COL_SPO2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + oi + ICON_GAP, _yFoot, oxF, m.strSpo2, j);
        x += ow + gap;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (tri > 0) {
            // glyphe Δ dessiné (absent des polices système)
            var by = _yFoot + tri / 2;
            dc.drawLine(x, by, x + tri, by);
            dc.drawLine(x, by, x + tri / 2, by - tri);
            dc.drawLine(x + tri / 2, by - tri, x + tri, by);
            x += tri + 4;
        }
        dc.drawText(x, _yFoot, rF, m.strRight, j);
    }

    //! Courbe FC glissante 60 s (rouge, comme le cœur). Pendant l'apnée, ligne de référence = FC_start.
    private function drawSparkline(dc as Graphics.Dc) as Void {
        var m = _model;
        var n = m.hrCount;
        if (n < 2) { return; }
        var lo = 250;
        var hi = 0;
        for (var i = 0; i < n; i++) {
            var v = m.hrAt(i);
            if (v < lo) { lo = v; }
            if (v > hi) { hi = v; }
        }
        var ref = _machine.isHold() ? m.hrStart : 0;
        if (ref > 0) {
            if (ref < lo) { lo = ref; }
            if (ref > hi) { hi = ref; }
        }
        if (hi - lo < 10) { var mid = (hi + lo) / 2; lo = mid - 5; hi = mid + 5; }
        var span = hi - lo;
        var hgt = _spY1 - _spY0;
        var wdt = _spX1 - _spX0;

        if (ref > 0) {
            var ry = _spY1 - (ref - lo) * hgt / span;
            dc.setColor(COL_REF, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(_spX0, ry, _spX1, ry);
        }

        dc.setColor(_mono ? Graphics.COLOR_WHITE : COL_HR, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        // aligné à droite : le plus récent au bord droit
        var px = _spX1 - (n - 1) * wdt / (HR_BUF - 1);
        var py = _spY1 - (m.hrAt(0) - lo) * hgt / span;
        for (var i = 1; i < n; i++) {
            var x = _spX1 - (n - 1 - i) * wdt / (HR_BUF - 1);
            var y = _spY1 - (m.hrAt(i) - lo) * hgt / span;
            dc.drawLine(px, py, x, y);
            px = x;
            py = y;
        }
        dc.setPenWidth(1);
    }

    // ------------------------------------------------------------------ Repos
    private function drawIdle(dc as Graphics.Dc) as Void {
        drawHeader(dc, COL_VENT, Graphics.COLOR_WHITE, Graphics.FONT_SMALL, "CAPNIA");
        drawSubscreen(dc, "");
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _cTop + _cH * 32 / 100, Graphics.FONT_MEDIUM, "START",
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _cTop + _cH * 54 / 100, Graphics.FONT_TINY, tx(T_PROTOCOLS),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(_mono ? Graphics.COLOR_WHITE : COL_RECOV, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _cTop + _cH * 82 / 100, Graphics.FONT_XTINY, tx(T_DRY_ONLY),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(_cx, _fTop + _fH * 12 / 100, Graphics.FONT_XTINY, tx(T_NEVER_ALONE),
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ------------------------------------------------------------------ Récapitulatif
    private function drawSummary(dc as Graphics.Dc) as Void {
        var m = _model;
        if (_hasSub) {
            drawHeader(dc, COL_NEUTRAL, Graphics.COLOR_WHITE, _phaseFonts[STATE_SUMMARY],
                       _machine.summaryPage == 0 ? _phaseNames[STATE_SUMMARY] : m.summaryTitle);
            drawSubscreen(dc, m.summaryPage);
        } else {
            drawHeader(dc, COL_NEUTRAL, Graphics.COLOR_WHITE, headerFont(dc, m.summaryTitle), m.summaryTitle);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var top = _hH + _h * 3 / 100;
        var step = (_h * 90 / 100 - top) / SUMMARY_LINES;
        for (var i = 0; i < SUMMARY_LINES; i++) {
            dc.drawText(_cx, top + step * i + step / 2, _sumFont, m.summaryLines[i],
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}
