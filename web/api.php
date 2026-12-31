<?php
declare(strict_types=1);
require_once __DIR__.'/backend.php';
vpsRequireUser();
if (!in_array($_SERVER['REQUEST_METHOD'], ['GET', 'HEAD'], true)) {
    if (!vpsSameOrigin() || !hash_equals(vpsCsrf(), $_SERVER['HTTP_X_CSRF_TOKEN'] ?? '')) {
        vpsJsonError('SESSION_CHANGED', 'Sign in again');
    }
}
fbProxy();
