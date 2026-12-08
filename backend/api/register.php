<?php
declare(strict_types=1);

require __DIR__ . '/bootstrap.php';
requirePost();

$data = readJsonBody();
$name = trim(is_string($data['name'] ?? null) ? $data['name'] : '');
$email = strtolower(trim(is_string($data['email'] ?? null) ? $data['email'] : ''));
$password = is_string($data['password'] ?? null) ? $data['password'] : '';

preg_match_all('/./us', $name, $characters);
if ($name === '' || count($characters[0]) > 100) {
    respond(422, ['message' => 'Nama wajib diisi dan maksimal 100 karakter.']);
}
if (strlen($email) > 254 || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
    respond(422, ['message' => 'Format email tidak valid.']);
}
if (strlen($password) < 8 || strlen($password) > 72) {
    respond(422, ['message' => 'Password harus terdiri dari 8 sampai 72 byte.']);
}

$passwordHash = password_hash($password, PASSWORD_DEFAULT);
if ($passwordHash === false) {
    error_log('EmoSense password hashing failed.');
    respond(500, ['message' => 'Password tidak dapat diproses. Coba lagi.']);
}

try {
    $statement = database()->prepare(
        'INSERT INTO users (name, email, password_hash) VALUES (:name, :email, :password_hash)'
    );
    $statement->execute([
        'name' => $name,
        'email' => $email,
        'password_hash' => $passwordHash,
    ]);
} catch (PDOException $error) {
    if (($error->errorInfo[1] ?? null) === 1062) {
        respond(409, ['message' => 'Email sudah terdaftar. Silakan masuk atau gunakan email lain.']);
    }

    error_log('EmoSense registration failed: ' . $error->getMessage());
    respond(500, ['message' => 'Pendaftaran gagal karena database mengalami masalah.']);
}

respond(201, ['message' => 'Akun berhasil dibuat.']);
