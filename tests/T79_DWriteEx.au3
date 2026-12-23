#Region ; T79 - self-test of DWriteEx.au3 (factory, fonts, text format, layout metrics).
;
; Everything is measured headlessly: font family count, alignment round trips,
; layout metrics (one line, two lines, bigger font, wrapping), minimum width,
; and the handle generations.
#EndRegion

#include "_Lib.au3"
#include "..\DWriteEx.au3"

T_Init("T79_DWriteEx")

; --- 1. factory et polices ---------------------------------------------------------------------
Local $hFactory = _DW_CreateFactory()
T_Check($hFactory > 0 And _DW_Alive($hFactory), "factory DirectWrite creee")
Local $hColl = _DW_Factory_GetSystemFontCollection($hFactory)
T_Check($hColl > 0, "collection de polices systeme")
Local $iFam = _DW_FontCollection_GetFamilyCount($hColl)
T_Check($iFam > 10, $iFam & " familles installees")

; --- 2. format de texte -------------------------------------------------------------------------
Local $hFmt = _DW_Factory_CreateTextFormat($hFactory, "Arial", 20)
T_Check($hFmt > 0, "format cree (Arial 20)")
T_Check(_DW_TextFormat_SetTextAlignment($hFmt, 2) = 1 And _DW_TextFormat_GetTextAlignment($hFmt) = 2, "alignement texte centre relu")
T_Check(_DW_TextFormat_SetParagraphAlignment($hFmt, 2) = 1 And _DW_TextFormat_GetParagraphAlignment($hFmt) = 2, "alignement paragraphe centre relu")
T_Check(_DW_TextFormat_SetWordWrapping($hFmt, 1) = 1 And _DW_TextFormat_GetWordWrapping($hFmt) = 1, "sans retour a la ligne")
T_Check(_DW_TextFormat_SetWordWrapping($hFmt, 0) = 1, "retour a la ligne reactive")

; --- 3. layout et metriques ---------------------------------------------------------------------
Local $hLay = _DW_Factory_CreateTextLayout($hFactory, "Hello", $hFmt, 1000, 1000)
T_Check($hLay > 0, "layout cree")
Local $aM = _DW_TextLayout_GetMetrics($hLay)
T_Check(IsArray($aM) And $aM[2] > 0 And $aM[3] > 0, "metriques " & (IsArray($aM) ? Round($aM[2], 1) & "x" & Round($aM[3], 1) : "aucune"))
T_Check($aM[4] = 1, "une ligne pour Hello")
Local $hLay2 = _DW_Factory_CreateTextLayout($hFactory, "Hello" & @CRLF & "World", $hFmt, 1000, 1000)
Local $aM2 = _DW_TextLayout_GetMetrics($hLay2)
T_Check($aM2[4] = 2, "deux lignes avec CRLF")
T_Check($aM2[3] > $aM[3], "deux lignes = plus haut")
Local $hFmt2 = _DW_Factory_CreateTextFormat($hFactory, "Arial", 40)
Local $hLay3 = _DW_Factory_CreateTextLayout($hFactory, "Hello", $hFmt2, 1000, 1000)
Local $aM3 = _DW_TextLayout_GetMetrics($hLay3)
T_Check($aM3[2] > $aM[2], "police 40 plus large que 20 (" & Round($aM3[2], 1) & " > " & Round($aM[2], 1) & ")")
Local $hLay4 = _DW_Factory_CreateTextLayout($hFactory, "Hello world, this is a long line", $hFmt, 60, 1000)
Local $aM4 = _DW_TextLayout_GetMetrics($hLay4)
T_Check($aM4[4] > 1, "boite etroite = " & $aM4[4] & " lignes")
Local $fMin = _DW_TextLayout_DetermineMinWidth($hLay4)
T_Check($fMin > 0, "largeur minimale " & Round($fMin, 1))

; --- 4. generations de handles --------------------------------------------------------------------
T_Check(_DW_Release($hLay3) = 1, "layout libere")
T_Check(Not _DW_Alive($hLay3), "handle libere : mort")
Local $r2 = _DW_Release($hLay3)
T_Check($r2 = 0 And @error = 2, "double liberation refusee")
Local $hLay5 = _DW_Factory_CreateTextLayout($hFactory, "x", $hFmt, 10, 10)
T_Check($hLay5 <> $hLay3 And _DW_Alive($hLay5), "slot recycle, handle different")

_DW_Release($hLay5)
_DW_Release($hLay4)
_DW_Release($hLay2)
_DW_Release($hLay)
_DW_Release($hFmt2)
_DW_Release($hFmt)
_DW_Release($hColl)
_DW_Release($hFactory)
T_Close()
