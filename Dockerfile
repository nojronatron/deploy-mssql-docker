# syntax=docker/dockerfile:1

ARG SA_PASSWORD
ARG EXTERNAL_PORT

FROM mcr.microsoft.com/mssql/server:2022-latest AS build

# Set environment variables for SQL Server
ENV ACCEPT_EULA=Y
ENV MSSQL_PID=Developer

# Switch to root to install dependencies and copy files
USER root

# Install curl and gnupg for package management
RUN apt-get update && apt-get install -y curl gnupg

# Install SQL Server command-line tools (sqlcmd Go version)
RUN curl https://packages.microsoft.com/keys/microsoft.asc | apt-key add - \
    && curl https://packages.microsoft.com/config/ubuntu/20.04/prod.list > /etc/apt/sources.list.d/mssql-release.list \
    && apt-get update \
    && ACCEPT_EULA=Y apt-get install -y sqlcmd \
    && echo 'export PATH="$PATH:/usr/bin"' >> ~/.bashrc

# Copy backup file and restore script to container
COPY AdventureWorksLT2022.bak /tmp/AdventureWorksLT2022.bak
COPY restore-backup.sql /tmp/restore-backup.sql

# Ensure proper permissions on copied files
RUN chown mssql:mssql /tmp/AdventureWorksLT2022.bak /tmp/restore-backup.sql

# Switch back to mssql user
USER mssql

# Expose SQL Server port (using internal port 1433, will map to 11433 externally)
EXPOSE 1433

# Create initialization script
USER root
RUN echo '#!/bin/bash\n\
set -e\n\
\n\
# Function to check if SQL Server is ready\n\
function wait_for_sql_server() {\n\
    local timeout=60\n\
    local count=0\n\
    \n\
    echo "Waiting for SQL Server to start..."\n\
    \n\
    while [ $count -lt $timeout ]; do\n\
        if sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SELECT 1" -C -b -o /dev/null 2>&1; then\n\
            echo "SQL Server is ready!"\n\
            return 0\n\
        fi\n\
        echo "SQL Server starting... ($count/$timeout)"\n\
        sleep 2\n\
        count=$((count + 1))\n\
    done\n\
    \n\
    echo "ERROR: SQL Server failed to start within timeout period"\n\
    return 1\n\
}\n\
\n\
# Function to restore database\n\
function restore_database() {\n\
    echo "Starting database restore..."\n\
    \n\
    # Check if AdventureWorks database already exists\n\
    if sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SELECT name FROM sys.databases WHERE name = '\''AdventureWorks'\''" -C -h -1 -W | grep -q "AdventureWorks"; then\n\
        echo "AdventureWorks database already exists, skipping restore."\n\
        return 0\n\
    fi\n\
    \n\
    # Restore the database\n\
    echo "Restoring AdventureWorks database from backup..."\n\
    if sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -C -i /tmp/restore-backup.sql; then\n\
        echo "Database restore completed successfully!"\n\
        \n\
        # Verify the database was restored\n\
        echo "Verifying database restoration..."\n\
        sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -C -Q "SELECT name FROM sys.databases WHERE name = '\''AdventureWorks'\''" -h -1\n\
    else\n\
        echo "ERROR: Database restore failed!"\n\
        return 1\n\
    fi\n\
}\n\
\n\
# Start SQL Server in background\n\
echo "Starting SQL Server..."\n\
/opt/mssql/bin/sqlservr &\n\
SQLSERVER_PID=$!\n\
\n\
# Wait for SQL Server to be ready\n\
if wait_for_sql_server; then\n\
    # Restore the database\n\
    restore_database\n\
    \n\
    echo "Initialization complete. SQL Server is ready for connections."\n\
    echo "Connect using: Server=localhost,sql_external_port User=sa Password=sql_sa_password"\n\
    \n\
    # Wait for SQL Server process to complete\n\
    wait $SQLSERVER_PID\n\
else\n\
    echo "Failed to start SQL Server"\n\
    exit 1\n\
fi' > /tmp/init-db.sh

# Make the script executable
RUN chmod +x /tmp/init-db.sh

# Switch back to mssql user for runtime
USER mssql

# Set the startup command
CMD ["/bin/bash", "/tmp/init-db.sh"]
