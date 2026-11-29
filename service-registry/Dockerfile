FROM maven:3.9.11-eclipse-temurin-17 AS build
WORKDIR /workspace
COPY pom.xml ./
RUN mvn -B -DskipTests dependency:go-offline
COPY src ./src
RUN mvn -B -DskipTests package

FROM eclipse-temurin:17-jre-jammy
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /app \
    && chown -R 10001:0 /app
WORKDIR /app
COPY --from=build --chown=10001:0 /workspace/target/*.jar /app/app.jar
USER 10001
EXPOSE 8761
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
