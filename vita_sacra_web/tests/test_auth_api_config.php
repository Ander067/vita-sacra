<?php

require_once dirname(__DIR__)
    . DIRECTORY_SEPARATOR
    . 'Conexiones'
    . DIRECTORY_SEPARATOR
    . 'auth.php';

$_ENV['VITA_SACRA_API_URL'] = 'https://api.example.test/base/';

if (obtenerRutaApiFotoPerfil() !== 'https://api.example.test/base') {
    throw new RuntimeException(
        'The API URL loaded after auth.php must be used for profile photos.'
    );
}

echo "Late-loaded API URL resolved successfully.\n";
