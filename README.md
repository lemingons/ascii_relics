# ascii_relics

Garść efektów demoscenowych na Commodore 64, pisanych w asemblerze 6502
(KickAssembler). Wszystko działa w trybie znakowym (PETSCII), bez grafiki
bitmapowej. Każdy efekt to osobny, samodzielny program.

## Efekty

| Plik | Opis |
|------|------|
| `fatum.asm` | Intro: logo „FATUM" z bloczków + cień + płynny hardware scroll |
| `plasma.asm` | Plazma na color RAM (rozdzielone sinusy), mieści się w 1 KB |
| `plasma_music.asm` | Plazma + muzyka SID grana z przerwania rastrowego |
| `starfield.asm` | Starfield 3D — gwiazdy lecące na widza (warp) |
| `starfield2.asm` | Starfield ze smugami + double buffering |
| `tunnel.asm` | Tunel wektorowy — pierścienie lecące na widza, perspektywa |
| `vector.asm` | Obracający się sześcian wireframe (pozycje liczone w kompilacji) |
| `vector_rt.asm` | Ten sam sześcian, ale obrót i perspektywa liczone **w realtime** |
| `vector_solid.asm` | Wypełniony sześcian z backface cullingiem |
| `vector_rt2.asm` | Dwa przeciwbieżne sześciany naraz, oba liczone w realtime |
| `hello.asm` | „Hello world" na start |

## Techniki

- Trygonometria i ciężka matematyka liczone przy kompilacji do tablic
  (gdzie się da), żeby runtime na 6502 to były głównie dodawania.
- Realtime 3D: tablica sinus, mnożenie znakowe przez tablicę ćwierćkwadratów
  (`a·b = sqr[|a|+|b|] − sqr[||a|−|b||]`), perspektywa przez tablicę `1/z`.
- Double buffering (dwa ekrany `$0400`/`$0800`, przełączane `$d018`) — bez migania.
- Płynny scroll przez `$d016`, rysowanie linii Bresenhamem, wypełnianie
  wielokątów skanliniowo.

## Budowanie

Potrzebny [KickAssembler](http://theweb.dk/KickAssembler/) (nie dołączony):

```sh
java -jar KickAss.jar vector_solid.asm
```

## Uruchamianie

W emulatorze VICE:

```sh
x64sc -autostart vector_solid.prg
```
