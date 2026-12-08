<?php
declare(strict_types=1);

require __DIR__ . '/bootstrap.php';
requirePost();

$data = readJsonBody();
$email = strtolower(trim(is_string($data['email'] ?? null) ? $data['email'] : ''));
$password = is_string($data['password'] ?? null) ? $data['password'] : '';

if ($email === '' || $password === '') {
    respond(422, ['message' => 'Email dan password wajib diisi.']);
}

$statement = database()->prepare(
    'SELECT name, email, password_hash FROM users WHERE email = :email LIMIT 1'
);
$statement->execute(['email' => $email]);
$user = $statement->fetch();

if (!$user || !password_verify($password, $user['password_hash'])) {
    respond(401, ['message' => 'Email atau password salah.']);
}

respond(200, [
    'message' => 'Login berhasil.',
    'user' => [
        'name' => $user['name'],
        'email' => $user['email'],
    ],
]);
