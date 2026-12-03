@rem Minimal Gradle wrapper bootstrap (Windows).
@rem Reads gradle/wrapper/gradle-wrapper.properties and runs a local
@rem Gradle install if present; on CI (Codemagic / GitHub Actions) the
@rem Linux `gradlew` is used instead, so this file is only a fallback.
@echo off
setlocal
set "APP_HOME=%~dp0"
if defined GRADLE_HOME (
  call "%GRADLE_HOME%\bin\gradle.bat" %*
  exit /b %ERRORLEVEL%
)
where gradle >nul 2>nul
if %ERRORLEVEL%==0 (
  call gradle %*
  exit /b %ERRORLEVEL%
)
echo gradlew.bat: no Gradle install found. Install Gradle 8.11.1 or use the Linux gradlew. 1>&2
exit /b 1
