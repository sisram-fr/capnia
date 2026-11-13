import Toybox.Lang;

// Écran monochrome (Descent G1) : sélectionné à la compilation via monkey.jungle
// (descentg1.excludeAnnotations exclut :color, les autres montres excluent :mono).

(:color)
function isMonoDisplay() as Boolean {
    return false;
}

(:mono)
function isMonoDisplay() as Boolean {
    return true;
}
