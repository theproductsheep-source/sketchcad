/// Troca as letras acentuadas do português e do espanhol pelas simples.
String stripAccents(String text) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const to = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
  final sb = StringBuffer();
  for (final r in text.runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    sb.write(i < 0 ? ch : to[i]);
  }
  return sb.toString();
}
