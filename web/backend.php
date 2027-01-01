<?php
declare(strict_types=1);

// The website's existing session and CSRF helpers are the sole browser login.
require_once '/opt/vps-auth/bootstrap.php';

function fbServers(): array {
    return json_decode(file_get_contents('/run/site-private/filebeans.json'), true, 16, JSON_THROW_ON_ERROR)['servers'];
}

function fbServer(): array {
    $servers = fbServers();
    $id = $_GET['server'] ?? '';
    if (!is_string($id) || !isset($servers[$id])) { http_response_code(404); exit; }
    return $servers[$id];
}

function fbRouteAllowed(string $method, string $route): bool {
    $read = '~^/(?:capabilities|fs/(?:sources|resources|content|thumbnail|uploads/[a-fA-F0-9-]+)|jobs|trash|drive/(?:files(?:/[A-Za-z0-9_-]+/(?:content|thumbnail))?|drives|trash|uploads/[a-f0-9]+))$~D';
    if ($method === 'GET' || $method === 'HEAD') return (bool)preg_match($read, $route);
    return match ($method) {
        'POST' => (bool)preg_match('~^/(?:protection/(?:lock|unlock)|fs/(?:folders|move|uploads/[a-fA-F0-9-]+(?:/complete)?)|jobs(?:/[a-f0-9]+/(?:cancel|retry))?|trash(?:/[A-Za-z0-9_-]+/(?:restore|purge))?|drive/(?:mutations|uploads))$~D', $route),
        'PUT' => (bool)preg_match('~^/(?:fs/uploads/[a-fA-F0-9-]+|drive/uploads/[a-f0-9]+)$~D', $route),
        default => false,
    };
}

function fbProxy(): never {
    $server = fbServer();
    $method = $_SERVER['REQUEST_METHOD'];
    $route = $_GET['route'] ?? '';
    if (!is_string($route) || !fbRouteAllowed($method, $route)) { http_response_code(404); exit; }
    $query = $_GET;
    unset($query['server'], $query['route'], $query['download'], $query['name']);
    $url = rtrim($server['url'], '/').'/v1'.$route;
    if ($query) $url .= '?'.http_build_query($query, '', '&', PHP_QUERY_RFC3986);
    $headers = ['Authorization: Bearer '.$server['token']];
    foreach (['Content-Type', 'Content-Range', 'Range', 'If-Range', 'If-Match', 'If-None-Match', 'Idempotency-Key', 'X-Confirm-Permanent'] as $name) {
        $value = $_SERVER['HTTP_'.str_replace('-', '_', strtoupper($name))] ?? ($name === 'Content-Type' ? ($_SERVER['CONTENT_TYPE'] ?? null) : null);
        if (is_string($value)) $headers[] = $name.': '.$value;
    }
    $curl = curl_init($url);
    $status = 502;
    $sent = false;
    ini_set('zlib.output_compression', '0');
    while (ob_get_level() > 0) { if (!ob_end_flush()) break; }
    ignore_user_abort(true);
    set_time_limit(0);
    header('Cache-Control: private, no-store');
    header('X-Accel-Buffering: no');
    header('X-Content-Type-Options: nosniff');
    header('Content-Security-Policy: sandbox');
    header('Referrer-Policy: no-referrer');
    curl_setopt_array($curl, [
        CURLOPT_CUSTOMREQUEST => $method, CURLOPT_HTTPHEADER => $headers,
        CURLOPT_FOLLOWLOCATION => false, CURLOPT_CONNECTTIMEOUT => 15,
        CURLOPT_LOW_SPEED_LIMIT => 1, CURLOPT_LOW_SPEED_TIME => 120,
        CURLOPT_HEADERFUNCTION => static function ($c, string $line) use (&$status): int {
            if (preg_match('~^HTTP/\S+ (\d+)~', $line, $m)) { $status = (int)$m[1]; http_response_code($status); }
            if (preg_match('/^(Content-Type|Content-Length|Content-Range|Accept-Ranges|ETag|Last-Modified|Content-Disposition):/i', $line)) header(trim($line));
            if (trim($line) === '' && isset($_GET['download']) && $status >= 200 && $status < 300) {
                $name = is_string($_GET['name'] ?? null) ? basename($_GET['name']) : 'download';
                header("Content-Disposition: attachment; filename*=UTF-8''".rawurlencode($name));
            }
            return strlen($line);
        },
        CURLOPT_WRITEFUNCTION => static function ($c, string $bytes) use (&$sent): int {
            $sent = true;
            echo $bytes;
            flush();
            return connection_aborted() ? 0 : strlen($bytes);
        },
    ]);
    if (!empty($server['caFile'])) curl_setopt($curl, CURLOPT_CAINFO, $server['caFile']);
    $input = null;
    if ($method === 'HEAD') curl_setopt($curl, CURLOPT_NOBODY, true);
    elseif ($method !== 'GET') {
        $input = fopen('php://input', 'rb');
        curl_setopt_array($curl, [CURLOPT_UPLOAD => true, CURLOPT_CUSTOMREQUEST => $method, CURLOPT_INFILE => $input,
            CURLOPT_INFILESIZE => (int)($_SERVER['CONTENT_LENGTH'] ?? 0)]);
    }
    try {
        $ok = curl_exec($curl);
        if ($ok === false && !$sent && !connection_aborted()) {
            http_response_code(502);
            header_remove('Content-Length');
            header('Content-Type: application/json');
            echo json_encode(['error'=>'Server unavailable']);
        }
    } finally {
        curl_close($curl);
        if (is_resource($input)) fclose($input);
    }
    exit;
}
