-- The official PostgreSQL entrypoint runs this once on an empty volume.
\getenv lab_db POSTGRES_DB
\getenv git_user GITEA_DB_USER
\getenv git_db GITEA_DB_NAME
\getenv git_password GITEA_DB_PASSWORD
\getenv ha_user HA_DB_USER
\getenv ha_db HA_DB_NAME
\getenv ha_password HA_DB_PASSWORD

CREATE ROLE :"git_user" LOGIN PASSWORD :'git_password';
CREATE ROLE :"ha_user" LOGIN PASSWORD :'ha_password';

CREATE DATABASE :"git_db" OWNER :"git_user" ENCODING 'UTF8' TEMPLATE template0;
CREATE DATABASE :"ha_db" OWNER :"ha_user" ENCODING 'UTF8' TEMPLATE template0;

REVOKE CONNECT ON DATABASE :"git_db" FROM PUBLIC;
REVOKE CONNECT ON DATABASE :"ha_db" FROM PUBLIC;
REVOKE CONNECT ON DATABASE :"lab_db" FROM PUBLIC;
