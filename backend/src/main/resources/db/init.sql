-- Create the application database with the requested Unicode settings if it is absent.
CREATE DATABASE IF NOT EXISTS smartvillage_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

-- Create the local application account if it is absent; replace the password placeholder before running.
CREATE USER IF NOT EXISTS 'omniai_user'@'localhost'
    IDENTIFIED BY 'CHANGE_ME_STRONG_PASSWORD';

-- Grant only the requested database-level privileges to the application account.
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES, DROP
    ON smartvillage_db.*
    TO 'omniai_user'@'localhost';

-- Apply the privilege changes immediately.
FLUSH PRIVILEGES;
