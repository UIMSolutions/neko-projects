Optional: Tabler lokal ablegen, damit die Oberfläche ohne Internet funktioniert.

  curl -o public/vendor/tabler.min.css https://cdn.jsdelivr.net/npm/@tabler/core@1.0.0-beta21/dist/css/tabler.min.css
  curl -o public/vendor/tabler.min.js  https://cdn.jsdelivr.net/npm/@tabler/core@1.0.0-beta21/dist/js/tabler.min.js

Fehlen die Dateien, lädt die Oberfläche Tabler automatisch vom CDN (jsDelivr).
