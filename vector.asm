// =====================================================================
//  ASCII VECTOR 2 - kozlujacy szescian, wireframe + perspektywa
//  (C64 / KickAssembler)
//
//  - obrot na DWOCH osiach (kozlowanie), rzut PERSPEKTYWICZNY
//  - wszystko liczone PRZY KOMPILACJI: dla kazdej klatki zapisane
//    pozycje 8 wierzcholkow (x,y) + kolor 12 krawedzi wg glebi
//  - w runtime: rysowanie 12 krawedzi linia (Bresenham, same dodawania)
//  - kolor krawedzi zalezny od glebi (blizej = jasniej)
// =====================================================================

.const SCREEN  = $0400
.const COLOR   = $d800
.const DOTCHAR = $51            // pelne kolko
.const RASTER  = $fc            // dolny border - bezpieczny update

.const CX = 20                  // srodek (kolumna)
.const CY = 12                  // srodek (wiersz)

// --- zero page ---
.const sp     = $02             // ($02/$03) wskaznik do ekranu
.const x0     = $04
.const y0     = $05
.const x1     = $06
.const y1     = $07
.const col    = $08
.const dx     = $09
.const dy     = $0a
.const sxd    = $0b             // kierunek X (+1/-1)
.const syd    = $0c             // kierunek Y (+1/-1)
.const err    = $0d
.const e2     = $0e
.const cpl    = $0f             // ($0f/$10) wskaznik do color RAM
.const cph    = $10
.const eCount = $11
.const ei     = $13             // licznik krawedzi
.const vxBase = $14             // ($14/$15) wskaznik na vxTab[step]
.const vyBase = $16             // ($16/$17)
.const cBase  = $18             // ($18/$19) wskaznik na colTab[step]
.const step   = $1a
.const mlo    = $1b             // pomocnicze do mnozenia step*N
.const mhi    = $1c

// --- parametry sceny (czas kompilacji) ---
.var STEPS = 64
.var D     = 3.5                // odleglosc kamery
.var FOCAL = 24.0               // ogniskowa
.var YASP  = 0.85               // korekta proporcji pionu

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main Program"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        // czysty ekran (kolor i tak ustawiamy per piksel przy rysowaniu)
        ldx #$00
clr:
        lda #$20
        sta SCREEN+$000,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2e8,x
        lda #$0b                // ciemnoszary (tlo dla ew. resztek)
        sta COLOR+$000,x
        sta COLOR+$100,x
        sta COLOR+$200,x
        sta COLOR+$2e8,x
        inx
        bne clr

        // tytul
        ldx #$00
ttl:
        lda titletxt,x
        sta SCREEN + 10,x
        lda #$01
        sta COLOR + 10,x
        inx
        cpx #titleEnd-titletxt
        bne ttl

        lda #$00
        sta step
        sta eCount

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
wait:
        lda $d012
        cmp #RASTER
        bne wait

        // --- skasuj poprzednia klatke ---
        jsr eraseAll

        // --- wskazniki bazowe na dane biezacego kata ---
        // vxBase = vxTab + step*8 ; vyBase = vyTab + step*8
        lda step
        sta mlo
        lda #$00
        sta mhi
        asl mlo
        rol mhi
        asl mlo
        rol mhi
        asl mlo
        rol mhi                 // step*8 w (mlo,mhi)
        lda mlo
        clc
        adc #<vxTab
        sta vxBase
        lda mhi
        adc #>vxTab
        sta vxBase+1
        lda mlo
        clc
        adc #<vyTab
        sta vyBase
        lda mhi
        adc #>vyTab
        sta vyBase+1

        // cBase = colTab + step*12
        lda step
        sta mlo
        lda #$00
        sta mhi
        asl mlo
        rol mhi
        asl mlo
        rol mhi                 // step*4
        lda mlo
        sta $1d                 // zapamietaj step*4
        lda mhi
        sta $1e
        asl mlo
        rol mhi                 // step*8
        lda mlo
        clc
        adc $1d
        sta mlo
        lda mhi
        adc $1e
        sta mhi                 // step*12
        lda mlo
        clc
        adc #<colTab
        sta cBase
        lda mhi
        adc #>colTab
        sta cBase+1

        // --- rysuj 12 krawedzi ---
        lda #$00
        sta ei
edgeLoop:
        ldx ei
        ldy edgeArrA,x
        lda (vxBase),y
        sta x0
        lda (vyBase),y
        sta y0
        ldy edgeArrB,x
        lda (vxBase),y
        sta x1
        lda (vyBase),y
        sta y1
        ldy ei
        lda (cBase),y
        sta col
        jsr drawLine
        inc ei
        lda ei
        cmp #12
        bne edgeLoop

        // --- nastepny kat ---
        inc step
        lda step
        cmp #STEPS
        beq wrap
        jmp frame
wrap:
        lda #$00
        sta step
        jmp frame

// =====================================================================
//  eraseAll - czysci komorki narysowane w poprzedniej klatce
// =====================================================================
eraseAll:
        ldx eCount
eA:
        cpx #$00
        beq eADone
        dex
        lda eHiBuf,x
        sta sp+1
        lda eLoBuf,x
        sta sp
        ldy #$00
        lda #$20
        sta (sp),y
        jmp eA
eADone:
        lda #$00
        sta eCount
        rts

// =====================================================================
//  drawLine - linia (x0,y0)-(x1,y1), Bresenham, kolor w 'col'
// =====================================================================
drawLine:
        // dx = abs(x1-x0); sxd
        lda x1
        sec
        sbc x0
        bcs dlXpos
        eor #$ff
        clc
        adc #$01
        sta dx
        lda #$ff
        sta sxd
        jmp dlY
dlXpos:
        sta dx
        lda #$01
        sta sxd
dlY:
        // dy = -abs(y1-y0); syd
        lda y1
        sec
        sbc y0
        bcs dlYpos
        eor #$ff
        clc
        adc #$01                // A = abs
        sta dy
        sec
        lda #$00
        sbc dy
        sta dy                  // dy = -abs
        lda #$ff
        sta syd
        jmp dlInit
dlYpos:
        sta dy                  // A = abs
        sec
        lda #$00
        sbc dy
        sta dy                  // dy = -abs
        lda #$01
        sta syd
dlInit:
        // err = dx + dy
        lda dx
        clc
        adc dy
        sta err

dlLoop:
        jsr plotCell
        // koniec?
        lda x0
        cmp x1
        bne dlStep
        lda y0
        cmp y1
        bne dlStep
        rts
dlStep:
        // e2 = 2*err
        lda err
        asl
        sta e2
        // if (e2 >= dy) { err+=dy; x0+=sxd }
        lda e2
        sec
        sbc dy
        bvc !+
        eor #$80
!:      bmi dlSkipX
        lda err
        clc
        adc dy
        sta err
        lda x0
        clc
        adc sxd
        sta x0
dlSkipX:
        // if (e2 <= dx) { err+=dx; y0+=syd }
        lda dx
        sec
        sbc e2
        bvc !+
        eor #$80
!:      bmi dlSkipY
        lda err
        clc
        adc dx
        sta err
        lda y0
        clc
        adc syd
        sta y0
dlSkipY:
        jmp dlLoop

// =====================================================================
//  plotCell - rysuje znak w (x0,y0) z kolorem 'col', zapisuje adres
//             do bufora kasowania (z zabezpieczeniem przed przepelnieniem)
// =====================================================================
plotCell:
        lda eCount
        cmp #$ff
        beq pcDone
        ldy y0
        lda rowLo,y
        clc
        adc x0
        sta sp
        lda rowHi,y
        adc #$00
        sta sp+1
        // znak
        ldy #$00
        lda #DOTCHAR
        sta (sp),y
        // kolor (color RAM = ekran + $d400)
        lda sp
        sta cpl
        lda sp+1
        clc
        adc #$d4
        sta cph
        lda col
        sta (cpl),y
        // zapisz adres do skasowania
        ldx eCount
        lda sp
        sta eLoBuf,x
        lda sp+1
        sta eHiBuf,x
        inc eCount
pcDone:
        rts

// =====================================================================
//  DANE: definicje geometrii (czas kompilacji)
// =====================================================================
.var VX = List().add(-1,  1,  1, -1, -1,  1,  1, -1)
.var VY = List().add(-1, -1,  1,  1, -1, -1,  1,  1)
.var VZ = List().add(-1, -1, -1, -1,  1,  1,  1,  1)

.var edgeA = List().add(0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3)
.var edgeB = List().add(1, 2, 3, 0, 5, 6, 7, 4, 4, 5, 6, 7)

// glebia wierzcholka v (z po obrocie + odleglosc kamery)
.function projZ(v, a) {
        .var x = VX.get(v)
        .var z = VZ.get(v)
        .var y = VY.get(v)
        .var z1 = -x*sin(a) + z*cos(a)
        .var z2 =  y*sin(a) + z1*cos(a)
        .return z2 + D
}
// rzut perspektywiczny X
.function projX(v, a) {
        .var x = VX.get(v)
        .var z = VZ.get(v)
        .var x1 = x*cos(a) + z*sin(a)
        .return round(CX + x1*FOCAL/projZ(v,a))
}
// rzut perspektywiczny Y
.function projY(v, a) {
        .var x = VX.get(v)
        .var y = VY.get(v)
        .var z = VZ.get(v)
        .var z1 = -x*sin(a) + z*cos(a)
        .var y2 =  y*cos(a) - z1*sin(a)
        .return round(CY - y2*FOCAL*YASP/projZ(v,a))
}
// kolor wg glebi (blizej = jasniej)
.function depthColor(zc) {
        .var c = $06            // niebieski (najdalej)
        .if (zc < 5.0) { .eval c = $0e }    // jasnoniebieski
        .if (zc < 4.0) { .eval c = $03 }    // cyjan
        .if (zc < 3.0) { .eval c = $01 }    // bialy (najblizej)
        .return c
}

// pozycje wierzcholkow dla kazdej klatki (kat = ten sam na obu osiach)
vxTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var v=0; v<8; v++) {
                .byte projX(v, s*2*PI/STEPS)
            }
        }
vyTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var v=0; v<8; v++) {
                .byte projY(v, s*2*PI/STEPS)
            }
        }
// kolor kazdej krawedzi dla kazdej klatki (srednia glebia)
colTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var e=0; e<12; e++) {
                .var za = projZ(edgeA.get(e), s*2*PI/STEPS)
                .var zb = projZ(edgeB.get(e), s*2*PI/STEPS)
                .byte depthColor((za+zb)/2)
            }
        }

// indeksy wierzcholkow krawedzi (runtime)
edgeArrA: .fill 12, edgeA.get(i)
edgeArrB: .fill 12, edgeB.get(i)

// adresy poczatkow wierszy (zeby nie mnozyc *40 w runtime)
rowLo: .fill 25, <(SCREEN + i*40)
rowHi: .fill 25, >(SCREEN + i*40)

// bufory adresow do kasowania
eLoBuf: .fill 256, 0
eHiBuf: .fill 256, 0

.encoding "screencode_upper"
titletxt:
        .text "ASCII VECTOR - FATUM"
titleEnd:
