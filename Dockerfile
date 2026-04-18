# CloudEagle Sync-Service - Spring Boot Dockerfile

# Build Stage
FROM maven:3.8.1-openjdk-11 as builder

WORKDIR /build

# Copy pom.xml and download dependencies (cache layer)
COPY pom.xml .
RUN mvn dependency:go-offline

# Copy source code
COPY src ./src

# Build application
RUN mvn clean package -DskipTests

# Runtime Stage
FROM openjdk:11-jre-slim

# Security: Create non-root user
RUN groupadd -r appuser && useradd -r -g appuser appuser

# Set working directory
WORKDIR /app

# Copy application from builder
COPY --from=builder /build/target/sync-service-*.jar app.jar

# Create health check script
RUN mkdir -p /app/scripts
COPY scripts/health-check.sh /app/scripts/
RUN chmod +x /app/scripts/health-check.sh

# Set ownership
RUN chown -R appuser:appuser /app

# Health check
HEALTHCHECK --interval=30s --timeout=5s --retries=3 --start-period=30s \
    CMD java -jar app.jar --check-health || exit 1

# Security: Use non-root user
USER appuser

# Expose ports
EXPOSE 8080 9090

# Application startup
ENTRYPOINT ["java", "-XX:+UseG1GC", "-XX:MaxRAMPercentage=75.0", "-jar", "/app/app.jar"]

# Build metadata
ARG BUILD_DATE
ARG VCS_REF
ARG VERSION

LABEL org.label-schema.build-date=$BUILD_DATE \
      org.label-schema.name="sync-service" \
      org.label-schema.description="Spring Boot sync-service for CloudEagle" \
      org.label-schema.vcs-ref=$VCS_REF \
      org.label-schema.vcs-url="https://github.com/cloudeagle/sync-service" \
      org.label-schema.vendor="CloudEagle" \
      org.label-schema.version=$VERSION \
      org.label-schema.schema-version="1.0"
