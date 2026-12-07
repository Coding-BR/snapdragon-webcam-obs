# Build limpo do APK debug 0.10.13 — 2026-12-06

## Execução

- Repositório: `Coding-BR/snapdragon-webcam-obs`, branch `main`.
- Comando: `.\gradlew.bat clean assembleDebug`.
- Resultado: `BUILD SUCCESSFUL`, 37 tarefas executadas em 1 min 23 s; Gradle 9.4.1.
- A compilação Kotlin e o empacotamento do APK terminaram sem erros.

## Artefato local

- Caminho: `app/build/outputs/apk/debug/app-debug.apk`.
- `versionName=0.10.13`, `versionCode=41`.
- Tamanho: 35.829.818 bytes.
- SHA-256: `1E59C9E0882A02099975C9E02186C1680477223B9EAD2B17EFA3BB87F344B1A8`.
- O APK está no diretório de build local, ignorado pelo Git; esta evidência publica apenas metadados e hash.

## Limites

O build prova que o código compila e que o pacote debug pode ser gerado. Não prova instalação ou execução no NX809J. Na verificação, `adb devices -l` não listou aparelhos; portanto não houve ensaio físico novo. A validação da S600L continua sendo exclusivamente pelo USB do PC.

O compilador emitiu avisos de APIs Android obsoletas para `statusBarColor` e `navigationBarColor` em `MainActivity.kt`; esses avisos não impediram o build.
