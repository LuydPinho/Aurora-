# AURORA para iOS (SwiftUI)

Reescrita do AURORA 2.0 (Android) em Swift/SwiftUI. Requer **Mac com Xcode 15+** e iOS 16 ou mais novo.

## Abrir no Xcode (jeito rápido, com XcodeGen)
1. `brew install xcodegen`
2. Na pasta `AURORA-iOS`: `xcodegen generate`
3. Abra `AURORA.xcodeproj`, escolha seu Team em *Signing & Capabilities* e rode no iPhone.

## Abrir no Xcode (sem XcodeGen)
1. File > New > Project > iOS App (SwiftUI), nome **AURORA**, Bundle ID `com.aurora.luyd`, mínimo iOS 16.
2. Apague o `ContentView.swift` e o `...App.swift` que o Xcode criou.
3. Arraste os arquivos `.swift` e o `Assets.xcassets` da pasta `AURORA/` para o projeto (marque *Copy items*).
4. Em *Signing & Capabilities* adicione **Background Modes > Audio, AirPlay and Picture in Picture**.
5. Em *Info* adicione `NSAppleMusicUsageDescription` (Privacy - Media Library Usage Description) com um texto explicando o acesso à música.

## Onde mexer
- `Config.swift`: link de compartilhar, nome do desenvolvedor, Instagram e client_id do Jamendo.
  Quando o app estiver na App Store/TestFlight, troque `shareURL` pelo link dele.
- `Theme.swift`: lista `THEMES` (adicione uma linha para criar um tema novo).

## O que veio do Android
Músicas, playlists, Recentemente tocado / Mais tocado, álbuns, artistas, busca, ocultar, excluídos recentemente (30 dias),
player com letra sincronizada (lrclib), velocidade, timer, shuffle/repetir, tela de bloqueio e fones,
Online (Jamendo) com download, temas, modo claro/escuro/AMOLED, vidro, aurora animada, vinil, tempo de reprodução,
backup (arquivo), Sobre com desenvolvedor e Instagram.

## O que NÃO veio (limites do iOS / Apple)
- **YouTube** (busca, vídeos, download): a Apple rejeita apps assim. Também removi a chave da API do código.
- **Equalizador e crossfade**: o AVPlayer não tem EQ nativo; daria para fazer com AVAudioEngine numa próxima etapa.
- **Pastas, nuvem por pasta e vídeos locais**: o iOS não expõe o sistema de arquivos como o Android.
- Músicas do Apple Music com DRM ou só na nuvem não tocam em apps de terceiros; o app ignora essas faixas.
  Para o resto, use o botão **+** (importar arquivos) ou a aba Online.
