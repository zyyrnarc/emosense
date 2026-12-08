<?php
declare(strict_types=1);

$origin = $_SERVER['HTTP_ORIGIN'] ?? '';
if ($origin !== '') {
    if (!preg_match('/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i', $origin)) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(['message' => 'Origin tidak diizinkan.']);
        exit;
    }

    header("Access-Control-Allow-Origin: $origin");
    header('Vary: Origin');
}

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

function respond(int $status, array $data): never
{
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}

function requirePost(): void
{
    if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
        header('Allow: POST, OPTIONS');
        respond(405, ['message' => 'Metode request tidak didukung.']);
    }
}

function readJsonBody(): array
{
    try {
        $data = json_decode(
            file_get_contents('php://input') ?: '',
            true,
            512,
            JSON_THROW_ON_ERROR
        );
    } catch (JsonException) {
        respond(400, ['message' => 'Data request tidak valid.']);
    }

    if (!is_array($data)) {
        respond(400, ['message' => 'Data request tidak valid.']);
    }

    return $data;
}

function database(): PDO
{
    static $connection;
    if ($connection instanceof PDO) {
        return $connection;
    }

    $host = getenv('EMOSENSE_DB_HOST') ?: '127.0.0.1';
    $name = getenv('EMOSENSE_DB_NAME') ?: 'emosense';
    $user = getenv('EMOSENSE_DB_USER') ?: 'root';
    $password = getenv('EMOSENSE_DB_PASSWORD') ?: '';

    try {
        $connection = new PDO(
            "mysql:host=$host;dbname=$name;charset=utf8mb4",
            $user,
            $password,
            [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
            ]
        );
    } catch (PDOException $error) {
        error_log('EmoSense database connection failed: ' . $error->getMessage());
        respond(
            500,
            ['message' => 'Database MySQL tidak bisa diakses. Cek service XAMPP dan konfigurasi database.']
        );
    }

    return $connection;
}
