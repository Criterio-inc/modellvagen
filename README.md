# Modellvågen

<img src="grafik/appikon.svg" width="96" align="right" alt="">

Vilken AI-modell klarar just ditt uppdrag bäst? Modellvågen är en Mac-app som
låter flera modeller göra samma analys av dina egna dokument, sida vid sida.
Appen mäter tiden, tokens, minnet och kostnaden. Svaren bedömer du själv,
gärna blint, utan att veta vilken modell som skrev vad. Till sist väger du ihop
allt efter det som betyder mest för ditt uppdrag, och kan fråga vågen varför
den landade som den gjorde.

Modellerna kan ligga i molnet eller köras på din egen dator. Ett dokument som
du märker som känsligt skickas aldrig till molnet.

## Det här gör appen

- Läser PDF, Word, RTF, OpenDocument-text, Markdown och vanlig text.
- Tar flera frågor i samma prov. Varje modell får varje fråga om varje
  dokument i ett eget anrop, och varje fråga blir en egen kolumn i resultatet,
  så att du kan bedöma svaren var för sig.
- Frågar Claude (Anthropic), OpenAI, Google Gemini, Mistral och OpenRouter med
  din egen API-nyckel, och modeller som körs på datorn via
  [Ollama](https://ollama.com).
- Mäter total tid, tid till första ordet, tokens in och ut, hur snabbt svaret
  skrivs, högsta minnet för modeller på datorn, och kostnaden när priset är
  känt.
- Har en egen flik för prestanda, med upprepade körningar och inbyggda
  provtexter i tre längder.
- Låter dig betygsätta träffsäkerhet, språk och struktur, och notera påhittade
  uppgifter. I fliken Granska blint ser du svaren som Svar A, B och C.
- Väger modellerna mot varandra efter säkerhet, kvalitet, språk, tid,
  tillgänglighet och kostnad, med reglage för hur mycket varje del ska väga.
- Har ett samtal där du kan ställa frågor om resultaten till en modell du
  väljer.

## Prestanda

Fliken Prestanda jämför bara fart och resurser, utan betyg och säkerhet. Kör
varje dokument en, tre eller fem gånger så ser du medianen, den kortaste och
den längsta tiden och hur mycket körningarna skiljer sig åt. För modeller på
datorn mäter appen också hur snabbt dokumentet läses in, hur lång tid det tar
att ladda modellen och hur mycket minne den tar.

De inbyggda provtexterna är 2 000, 20 000 och 80 000 tecken långa och visar
hur tiden växer med dokumentets längd. Det är påhittade föreningsprotokoll, så
de kan skickas till vilken modell som helst.

Mellan modellerna tömmer appen Ollamas minne. Varje modell börjar då från en
kallstart och delar inte minnet med den förra. Tänkande är avstängt för
modeller på datorn från början, eftersom det annars tar det mesta av
svarstiden. Båda går att ändra i inställningarna. I fliken Väg finns också
profilen Prestanda, som bara räknar tid, tillgänglighet och kostnad.

## Känsliga dokument

Varje dokument har en molnspärr. Är dokumentet märkt som känsligt får bara
modeller som körs på den här datorn läsa det. Spärren ligger i appens kärna,
[`Sources/VagKarna/Molnsparr.swift`](Sources/VagKarna/Molnsparr.swift), och
har egna tester. Ollama-modeller som körs i Ollamas moln, och Ollama på en
annan dator, räknas som moln.

Samtalet med vågen ser mätvärden, betyg och svaren på de dokument som inte är
känsliga. Svar på känsliga dokument och dina anteckningar om dem skickas aldrig
med, oavsett vilken modell du pratar med.

## Nycklar och data

- API-nycklarna sparas i macOS-nyckelringen. Appen visar dem aldrig igen efter
  att du sparat dem.
- Dokument, svar och betyg sparas bara på din dator, i
  `~/Library/Application Support/Modellvagen`.
- Appen har inget konto, ingen egen server och ingen statistik. Den enda
  trafiken går till de tjänster du själv valt.
- Det du skickar till en molntjänst omfattas av den tjänstens villkor.

## Kom igång

1. Hämta skivavbilden under
   [Releases](https://github.com/Criterio-inc/modellvagen/releases/latest),
   öppna den och dra Modellvågen till Program. Du kan också bygga appen
   själv, se nedan.
2. För modeller på datorn: installera Ollama och hämta en modell med
   `ollama pull <modell>`. På en Mac med 48 GB minne gav `gemma4:26b` bäst
   svensk dokumentanalys i våra prov. Med mindre minne är `gemma4:12b` ett
   bra första val.
3. För molnmodeller: öppna Inställningar och lägg in en nyckel för varje
   tjänst du vill använda.

Första gången appen startar visar den en kort introduktion, som också finns
under Hjälp. Ett tomt prov har en lista över vad som återstår innan det kan
köras: dokument, frågor och modeller.

## Bygga själv

Det krävs macOS 14 eller senare och Swift 6.2 (Xcode 26).

```bash
swift test
scripts/bygg-app.sh
```

Appen hamnar i `dist/Modellvagen.app`. `scripts/bygg-app.sh --installera`
lägger den också i Program. `scripts/release.sh` gör en notariserad
skivavbild, och kräver ett Developer ID-certifikat och en notarytool-profil.

Koden är uppdelad i två delar. `VagKarna` är logiken utan gränssnitt:
leverantörer, molnspärr, mätning och vågens poäng. `Modellvagen` är appen i
SwiftUI.

## Licens

MIT, se [LICENSE](LICENSE). Typsnitten Space Grotesk och JetBrains Mono följer
SIL Open Font License 1.1.

## In English

Modellvågen ("the model scale") is a macOS app for comparing AI models on your
own documents. It runs one or more questions per document through cloud models (Anthropic,
OpenAI, Gemini, Mistral, OpenRouter, with your own API keys) and local models
via Ollama, measures time, tokens, memory and cost, lets you rate the answers,
blind if you like, and weighs the models against what matters for your task.
Documents marked sensitive are never sent to a cloud model. The interface is
in Swedish. MIT licensed.
