# Étape 1 : compilation, tests et packaging avec Gradle (JDK 21)
FROM eclipse-temurin:21-jdk AS build
WORKDIR /app

# Copier d'abord le wrapper et la configuration Gradle : Gradle et les
# dépendances restent en cache tant que ces fichiers ne changent pas
COPY gradlew build.gradle settings.gradle ./
COPY gradle ./gradle
RUN ./gradlew --no-daemon dependencies

# Un test en échec interrompt la construction de l'image
COPY . .
RUN ./gradlew --no-daemon clean test bootWar

# Étape 2 : Tomcat 10.1.24 (version exigée par le README) exécute le WAR
FROM tomcat:10.1.24-jre21-temurin-jammy

# ROOT.war : l'application est servie à la racine (/) et non sous /nom-du-war
COPY --from=build /app/build/libs/*.war webapps/ROOT.war

# Ne pas exécuter Tomcat en root
RUN useradd --system --no-create-home tomcat \
    && chown -R tomcat webapps work temp logs conf
USER tomcat

EXPOSE 8080
