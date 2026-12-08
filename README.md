# emosense

A new Flutter project.

## Backend MySQL XAMPP

Pendaftaran dan login menggunakan API PHP di `backend/api` dan database MySQL
di XAMPP. Password di-hash oleh PHP sebelum disimpan.

1. Jalankan Apache dan MySQL dari XAMPP.
2. Buka phpMyAdmin (`http://localhost/phpmyadmin`), pilih **Import**, lalu
   impor `backend/schema.sql`.
3. Salin folder `backend` ke `C:\xampp\htdocs\emosense\backend`.
4. Nilai koneksi default API cocok untuk XAMPP lokal (`root`, password kosong).
   Jika MySQL-mu memakai password, atur environment variable
   `EMOSENSE_DB_PASSWORD` untuk Apache. Host, nama database, dan user bisa
   diatur dengan `EMOSENSE_DB_HOST`, `EMOSENSE_DB_NAME`, dan `EMOSENSE_DB_USER`.
5. Untuk Flutter Web di komputer yang sama, URL default API adalah
   `http://localhost/emosense/backend/api`. Jika folder di `htdocs` berbeda,
   jalankan Flutter dengan `--dart-define=API_BASE_URL=http://localhost/<folder>/backend/api`.
6. Untuk Android Emulator, gunakan alamat host emulator:
   `--dart-define=API_BASE_URL=http://10.0.2.2/emosense/backend/api`.
   Untuk HP fisik, ganti `10.0.2.2` dengan IP komputer di jaringan lokal dan
   izinkan Apache melewati firewall.

HTTP tanpa enkripsi hanya diizinkan untuk build Android debug. Gunakan HTTPS
dan akun MySQL dengan password untuk deployment.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
