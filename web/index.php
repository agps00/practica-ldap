<?php
// Login contra el servidor LDAP (daw2.com)
// Ubicación en la VM xampp: /opt/lampp/htdocs/ldap/index.php

$servidor = "ldap://192.168.56.10";
$base     = "dc=daw2,dc=com";

$error   = "";
$usuario = null;
$grupos  = [];

if ($_SERVER["REQUEST_METHOD"] === "POST") {
    $uid      = trim($_POST["usuario"] ?? "");
    $password = $_POST["password"] ?? "";

    // Una contraseña vacía haría un bind anónimo que LDAP acepta: hay que rechazarla
    if ($uid === "" || $password === "") {
        $error = "Introduce usuario y contraseña.";
    } else {
        $conexion = ldap_connect($servidor);
        ldap_set_option($conexion, LDAP_OPT_PROTOCOL_VERSION, 3);

        // 1. Buscar el DN del usuario. ldap_escape evita la inyección LDAP
        $uidSeguro = ldap_escape($uid, "", LDAP_ESCAPE_FILTER);
        $filtro    = "(&(objectClass=posixAccount)(uid=$uidSeguro))";
        // Solo pedimos atributos públicos: nunca userPassword
        $atributos = ["uid", "cn", "mail", "uidNumber", "gidNumber", "homeDirectory", "loginShell"];

        $busqueda = @ldap_search($conexion, $base, $filtro, $atributos);
        $entradas = $busqueda ? ldap_get_entries($conexion, $busqueda) : ["count" => 0];

        // 2. Comprobar la contraseña haciendo bind con el DN encontrado
        if ($entradas["count"] === 1 && @ldap_bind($conexion, $entradas[0]["dn"], $password)) {
            $usuario = $entradas[0];

            // 3. Buscar los grupos en los que aparece como memberUid
            $filtroGrupos = "(&(objectClass=posixGroup)(memberUid=$uidSeguro))";
            $busquedaG = ldap_search($conexion, $base, $filtroGrupos, ["cn", "gidNumber"]);
            $resultado = ldap_get_entries($conexion, $busquedaG);
            for ($i = 0; $i < $resultado["count"]; $i++) {
                $grupos[] = $resultado[$i]["cn"][0] . " (" . $resultado[$i]["gidnumber"][0] . ")";
            }
        } else {
            // Mensaje genérico: no revelamos si falla el usuario o la contraseña
            $error = "Usuario o contraseña incorrectos.";
        }
        ldap_unbind($conexion);
    }
}

// Escapa texto antes de mostrarlo en HTML
function h($texto) {
    return htmlspecialchars($texto, ENT_QUOTES, "UTF-8");
}
?>
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <title>Login LDAP - daw2.com</title>
    <style>
        body { font-family: sans-serif; background: #f0f2f5; display: flex; justify-content: center; padding-top: 60px; }
        .caja { background: #fff; padding: 30px; border-radius: 8px; width: 360px; box-shadow: 0 2px 8px rgba(0,0,0,.1); }
        h1 { font-size: 20px; margin-top: 0; }
        input { width: 100%; padding: 8px; margin: 6px 0 14px; box-sizing: border-box; }
        button { width: 100%; padding: 10px; background: #2b6cb0; color: #fff; border: 0; border-radius: 4px; cursor: pointer; }
        .error { background: #fde2e2; color: #9b1c1c; padding: 10px; border-radius: 4px; margin-bottom: 14px; }
        table { width: 100%; border-collapse: collapse; }
        td { padding: 6px; border-bottom: 1px solid #eee; overflow-wrap: anywhere; }
        td:first-child { font-weight: bold; width: 40%; }
    </style>
</head>
<body>
<div class="caja">
<?php if ($usuario): ?>
    <h1>Bienvenido, <?= h($usuario["cn"][0]) ?></h1>
    <table>
        <tr><td>Usuario</td><td><?= h($usuario["uid"][0]) ?></td></tr>
        <tr><td>DN</td><td><?= h($usuario["dn"]) ?></td></tr>
        <tr><td>Correo</td><td><?= h($usuario["mail"][0] ?? "-") ?></td></tr>
        <tr><td>UID</td><td><?= h($usuario["uidnumber"][0]) ?></td></tr>
        <tr><td>GID principal</td><td><?= h($usuario["gidnumber"][0]) ?></td></tr>
        <tr><td>Directorio</td><td><?= h($usuario["homedirectory"][0]) ?></td></tr>
        <tr><td>Shell</td><td><?= h($usuario["loginshell"][0]) ?></td></tr>
        <tr><td>Grupos</td><td><?= h(implode(", ", $grupos) ?: "-") ?></td></tr>
    </table>
    <p><a href="">Cerrar sesión</a></p>
<?php else: ?>
    <h1>Acceso LDAP · daw2.com</h1>
    <?php if ($error): ?><div class="error"><?= h($error) ?></div><?php endif; ?>
    <form method="post">
        <label>Usuario</label>
        <input type="text" name="usuario" required>
        <label>Contraseña</label>
        <input type="password" name="password" required>
        <button type="submit">Entrar</button>
    </form>
<?php endif; ?>
</div>
</body>
</html>
