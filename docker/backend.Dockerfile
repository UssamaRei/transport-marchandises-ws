FROM maven:3.9.10-eclipse-temurin-21 AS build
ARG MODULE
WORKDIR /build
COPY services/${MODULE}/pom.xml ./pom.xml
COPY services/${MODULE}/src ./src
RUN --mount=type=cache,target=/root/.m2,sharing=locked mvn -B -ntp package -Dmaven.test.skip=true

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/*.jar /app/app.jar
COPY --chmod=755 docker/backend-healthcheck.sh /app/healthcheck.sh
USER 10001:10001
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
