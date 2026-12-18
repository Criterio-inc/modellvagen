# Modellvågen

Mac-app i SwiftUI som jämför AI-modeller på egna dokument. Publikt repo under
MIT-licens: inga kundnamn, inga privata sökvägar och inga riktiga dokument i
koden, testerna eller historiken.

## Regler

- **Molnspärren är grunden.** Ett dokument märkt känsligt får bara läsas av en
  modell som körs på datorn (`Molnspärr.fårLäsa`). Varje väg som skickar text
  till en modell, också samtalet, ska gå genom spärren eller
  `Samtalsunderlag`, och ha ett test.
- **API-nycklar** ligger i nyckelringen (`Nyckelring.swift`) och visas aldrig
  i gränssnittet, i loggar eller i felmeddelanden.
- **Mätningen ska vara ärlig.** Ingen reservmodell, inga omförsök som byter
  modell och inga tyst förkortade dokument. Det som inte ryms eller avböjs
  syns som det är.
- `docs/` är gitignorerad och innehåller arbetsanteckningar. Den pushas aldrig.
- Gränssnittet är på svenska. Skriv rakt och vardagligt, utan tankstreck som
  lim mellan satser.

## Bygga och testa

```bash
swift test
scripts/bygg-app.sh --installera
```

Anthropic anropas med rå HTTP (`anthropic-version: 2026-10-21`). Swift har
inget officiellt SDK. Övriga molntjänster går via deras OpenAI-kompatibla
gränssnitt, Ollama via `/api/chat` så att kontextfönstret kan sättas.
