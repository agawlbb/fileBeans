CREATE TABLE IF NOT EXISTS fb_hosting_access (
 id CHAR(32) PRIMARY KEY,
 hosting_id VARCHAR(48) NOT NULL,
 requested_at BIGINT NOT NULL,
 method VARCHAR(32) NOT NULL,
 remote_addr VARCHAR(64) NOT NULL,
 forwarded_for TEXT NOT NULL,
 user_agent TEXT NOT NULL,
 status_code SMALLINT NOT NULL,
 bytes_sent BIGINT NOT NULL,
 duration_ms BIGINT NOT NULL,
 INDEX hosting_access_link_time(hosting_id,requested_at),
 INDEX hosting_access_time(requested_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
