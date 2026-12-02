<p align="center">
  <img src="assets/images/noponto_logo.png" alt="NoPonto Logo" width="112" />
</p>

# NoPonto (App Mobile Open Source)

Aplicativo mobile **open source**, sem anúncios e feito em **Flutter** para acompanhamento de ônibus em tempo real, radar de paradas próximas e planejamento de rotas multimodais (Ponto A para Ponto B) em João Pessoa (PB).

## Principais Funcionalidades
- **Mapa rápido com paleta Uber (Dark e Light)** e design Material You 3 orgânico.
- **Radar de Paradas Próximas** com clustering em tempo real e cache offline (SQLite).
- **Rastreamento ao Vivo com Ônibus 3D** e indicador transparente de frescor de sinal (GPS ao vivo, passageiro a bordo, tabela oficial ou simulação).
- **Horário da Frota (SEMOB/SINTUR e Tetéu):** avisa quando a linha está fora de operação e exatamente quando volta.
- **Roteamento Multimodal (Para onde vamos?):** rotas diretas e com baldeação, selo de integração gratuita (Passe Legal), seleção de local no mapa e navegação guiada passo a passo.
- **Modo Viagem (Copiloto):** contagem de paradas, cronômetro de integração temporal, alerta sonoro/vibratório 2 paradas antes de descer e reportes comunitários de 1 toque.
- **Widget na Tela Inicial (Android)** para acompanhar sua parada favorita sem abrir o app.

## Download do APK (Android)
Acesse a aba [**Releases**](https://github.com/YanEmmanuel/NoPonto/releases) e baixe o arquivo `NoPonto-v*-android.apk` mais recente.

## Como rodar em desenvolvimento
```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=https://api.nopono.yandev.cc
```

Para rodar os testes unitários:
```bash
flutter test
```

## Gerar nova Release (APK automático)
Ao publicar uma tag `v*` (exemplo: `git tag v0.3.1 && git push origin v0.3.1`), o GitHub Actions testa o projeto, compila o APK release apontando para `https://api.nopono.yandev.cc` e anexa o instalador automaticamente em **Releases**.

## Licença
Distribuído sob a licença **MIT**. Veja o arquivo `LICENSE` para mais detalhes.
