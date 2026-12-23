// The parts of a new document besides its text: styles, settings and theme,
// as Word 2013 to 2021 makes them (the "Office" theme). With them the
// document looks the same in every program; without them each program takes
// defaults of its own (current versions of Word: Aptos).

part of '../../wo_docx.dart';

const String _nsA = 'http://schemas.openxmlformats.org/drawingml/2006/main';

// The defaults (Calibri 11 pt, 8 pt after a paragraph, 1.08 lines) and the
// default style of each type. The other built-in styles are added when they
// are used (see [WoSetParagraphStyle], [WoInsertTable]).
const String _blankStyles = '<w:styles xmlns:w="$woNsW"><w:docDefaults>'
    '<w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:eastAsia="Calibri" w:hAnsi="Calibri" w:cs="Times New Roman" '
    'w:asciiTheme="minorHAnsi" w:eastAsiaTheme="minorHAnsi" w:hAnsiTheme="minorHAnsi" w:cstheme="minorBidi"/>'
    '<w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="259" w:lineRule="auto"/></w:pPr></w:pPrDefault>'
    '</w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
    '<w:style w:type="character" w:default="1" w:styleId="DefaultParagraphFont">'
    '<w:name w:val="Default Paragraph Font"/><w:uiPriority w:val="1"/><w:semiHidden/><w:unhideWhenUsed/></w:style>'
    '<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/>'
    '<w:uiPriority w:val="99"/><w:semiHidden/><w:unhideWhenUsed/><w:tblPr><w:tblInd w:w="0" w:type="dxa"/>'
    '<w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/>'
    '<w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>'
    '<w:style w:type="numbering" w:default="1" w:styleId="NoList"><w:name w:val="No List"/>'
    '<w:uiPriority w:val="99"/><w:semiHidden/><w:unhideWhenUsed/></w:style>'
    '</w:styles>';

const String _nsWord = 'http://schemas.microsoft.com/office/word';

// Compatibility mode 15 (Word 2013 and later); without it Word opens a
// document in a compatibility mode.
const String _blankSettings = '<w:settings xmlns:w="$woNsW"><w:defaultTabStop w:val="720"/>'
    '<w:characterSpacingControl w:val="doNotCompress"/><w:compat>'
    '<w:compatSetting w:name="compatibilityMode" w:uri="$_nsWord" w:val="15"/>'
    '<w:compatSetting w:name="overrideTableStyleFontSizeAndJustification" w:uri="$_nsWord" w:val="1"/>'
    '<w:compatSetting w:name="enableOpenTypeFeatures" w:uri="$_nsWord" w:val="1"/>'
    '<w:compatSetting w:name="doNotFlipMirrorIndents" w:uri="$_nsWord" w:val="1"/>'
    '<w:compatSetting w:name="differentiateMultirowTableHeaders" w:uri="$_nsWord" w:val="1"/>'
    '</w:compat>'
    '<w:clrSchemeMapping w:bg1="light1" w:t1="dark1" w:bg2="light2" w:t2="dark2" w:accent1="accent1" '
    'w:accent2="accent2" w:accent3="accent3" w:accent4="accent4" w:accent5="accent5" w:accent6="accent6" '
    'w:hyperlink="hyperlink" w:followedHyperlink="followedHyperlink"/>'
    '</w:settings>';

// The colours and fonts of the theme. The schema also wants three fills,
// lines, effects and backgrounds (for shapes): plain ones.
final String _blankTheme = () {
  String colour(String name, String value) => '<a:$name><a:srgbClr val="$value"/></a:$name>';
  String fonts(String name, String latin) =>
      '<a:$name><a:latin typeface="$latin"/><a:ea typeface=""/><a:cs typeface=""/></a:$name>';
  const String fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
  String line(int width) => '<a:ln w="$width">$fill<a:prstDash val="solid"/></a:ln>';
  const String effect = '<a:effectStyle><a:effectLst/></a:effectStyle>';
  return '<a:theme xmlns:a="$_nsA" name="Office Theme"><a:themeElements><a:clrScheme name="Office">'
      '<a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>'
      '<a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
      '${colour('dk2', '44546A')}${colour('lt2', 'E7E6E6')}${colour('accent1', '4472C4')}'
      '${colour('accent2', 'ED7D31')}${colour('accent3', 'A5A5A5')}${colour('accent4', 'FFC000')}'
      '${colour('accent5', '5B9BD5')}${colour('accent6', '70AD47')}${colour('hlink', '0563C1')}'
      '${colour('folHlink', '954F72')}</a:clrScheme>'
      '<a:fontScheme name="Office">${fonts('majorFont', 'Calibri Light')}${fonts('minorFont', 'Calibri')}</a:fontScheme>'
      '<a:fmtScheme name="Office"><a:fillStyleLst>$fill$fill$fill</a:fillStyleLst>'
      '<a:lnStyleLst>${line(6350)}${line(12700)}${line(19050)}</a:lnStyleLst>'
      '<a:effectStyleLst>$effect$effect$effect</a:effectStyleLst>'
      '<a:bgFillStyleLst>$fill$fill$fill</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
}();
