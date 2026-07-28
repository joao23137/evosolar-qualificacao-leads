/**
 * ============================================================
 * EVOSOLAR — Recebedor do relatório da quinzena → Google Sheets
 * ============================================================
 *
 * Grava em duas abas:
 *   "Consolidado"  1 linha por unidade × quinzena
 *   "Criativos"    1 linha por criativo de cada relatório
 *
 * Reenvio do mesmo relatório ATUALIZA a linha, não duplica.
 * Isso permite ao comercial corrigir um número e reenviar.
 *
 * COMO PUBLICAR (5 minutos, uma única vez)
 *
 * 1. Abra script.google.com com a conta marketing@evosolar.com.br
 * 2. Novo projeto > apague o conteúdo > cole este arquivo inteiro
 * 3. Troque o TOKEN abaixo por uma senha sua (qualquer texto)
 * 4. Salve. Rode a função  criarPlanilha()  uma vez
 *    - autorize quando pedir (é a sua própria conta)
 *    - o link da planilha aparece nos Registros
 * 5. Implantar > Nova implantação > tipo: App da Web
 *    - Executar como:      Eu
 *    - Quem pode acessar:  Qualquer pessoa
 *    - Implantar > copie a URL que termina em /exec
 * 6. Me mande essa URL e o TOKEN que eu fixo no formulário
 *
 * IMPORTANTE: a cada alteração neste código, use
 * Implantar > Gerenciar implantações > editar > Nova versão.
 * Sem isso a URL continua servindo o código antigo.
 */

var TOKEN = 'troque-esta-senha';
var ABA_CONSOLIDADO = 'Consolidado';
var ABA_CRIATIVOS = 'Criativos';

// ============================================================
// RECEBE O RELATÓRIO
// ============================================================

function doPost(e) {

  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(30000);
  } catch (err) {
    return resposta({ ok: false, error: 'planilha ocupada, tente de novo' });
  }

  try {
    var body = JSON.parse(e.postData.contents);

    if (TOKEN && String(body.token || '') !== TOKEN) {
      return resposta({ ok: false, error: 'token invalido' });
    }

    var rels = body.relatorios || [];
    var cris = body.criativos || [];
    if (!rels.length) return resposta({ ok: true, gravados: 0, atualizados: 0 });

    var res = gravarConsolidado(rels, body.cols || []);
    var nCri = gravarCriativos(cris, body.colsCriativos || [], rels);

    return resposta({
      ok: true,
      gravados: res.novos,
      atualizados: res.atualizados,
      criativos: nCri
    });

  } catch (err) {
    return resposta({ ok: false, error: String(err) });
  } finally {
    lock.releaseLock();
  }
}

// teste de conexão usado pelo botão "Só testar" do formulário
function doGet() {
  return resposta({ ok: true, servico: 'evosolar-relatorios', planilha: !!idPlanilha() });
}

// ============================================================
// ABA CONSOLIDADO — 1 linha por unidade × quinzena
// ============================================================

function gravarConsolidado(rels, cols) {

  var aba = pegarAba(ABA_CONSOLIDADO, cols, 'COLS');
  var chaves = chavesDe('COLS', aba);

  // mapa ID -> número da linha
  var ondeEsta = {};
  var ultima = aba.getLastRow();
  if (ultima > 1) {
    aba.getRange(2, 1, ultima - 1, 1).getValues().forEach(function (r, i) {
      if (r[0]) ondeEsta[String(r[0])] = i + 2;
    });
  }

  var novos = 0, atualizados = 0;

  rels.forEach(function (rel) {
    var id = String(rel._id || '');
    if (!id) return;

    var linha = chaves.map(function (k) {
      var v = rel[k];
      return (v === undefined || v === null) ? '' : v;
    });

    if (ondeEsta[id]) {
      aba.getRange(ondeEsta[id], 1, 1, linha.length).setValues([linha]);
      atualizados++;
    } else {
      aba.appendRow(linha);
      ondeEsta[id] = aba.getLastRow();
      novos++;
    }
  });

  return { novos: novos, atualizados: atualizados };
}

// ============================================================
// ABA CRIATIVOS — 1 linha por criativo
// ============================================================

function gravarCriativos(cris, cols, rels) {

  if (!cris.length) return 0;

  var aba = pegarAba(ABA_CRIATIVOS, cols, 'COLS_CRI');
  var chaves = chavesDe('COLS_CRI', aba);

  // apaga as linhas dos relatórios que estão sendo reenviados,
  // para o criativo removido pelo comercial não ficar sobrando
  var ids = {};
  rels.forEach(function (r) { if (r._id) ids[String(r._id)] = true; });

  var ultima = aba.getLastRow();
  if (ultima > 1) {
    var idsNaPlanilha = aba.getRange(2, 1, ultima - 1, 1).getValues();
    for (var i = idsNaPlanilha.length - 1; i >= 0; i--) {
      if (ids[String(idsNaPlanilha[i][0])]) aba.deleteRow(i + 2);
    }
  }

  var linhas = cris.map(function (c) {
    return chaves.map(function (k) {
      var v = c[k];
      return (v === undefined || v === null) ? '' : v;
    });
  });

  aba.getRange(aba.getLastRow() + 1, 1, linhas.length, chaves.length).setValues(linhas);
  return linhas.length;
}

// ============================================================
// PLANILHA
// ============================================================

function criarPlanilha() {
  var ss = SpreadsheetApp.create('Relatórios · Tráfego Pago — Evosolar');
  PropertiesService.getScriptProperties().setProperty('SHEET_ID', ss.getId());
  ss.getSheets()[0].setName(ABA_CONSOLIDADO);
  ss.insertSheet(ABA_CRIATIVOS);
  Logger.log('=========================================');
  Logger.log('Planilha criada: ' + ss.getUrl());
  Logger.log('Abas: ' + ABA_CONSOLIDADO + ' e ' + ABA_CRIATIVOS);
  Logger.log('Agora faça: Implantar > Nova implantação > App da Web.');
  Logger.log('=========================================');
}

function idPlanilha() {
  return PropertiesService.getScriptProperties().getProperty('SHEET_ID');
}

function pegarAba(nome, cols, propKey) {
  var id = idPlanilha();
  if (!id) throw new Error('rode criarPlanilha() primeiro');

  var ss = SpreadsheetApp.openById(id);
  var aba = ss.getSheetByName(nome) || ss.insertSheet(nome);

  // primeira gravação: escreve o cabeçalho que o formulário mandou
  if (aba.getLastRow() === 0 && cols.length) {
    var titulos = cols.map(function (c) { return c.l; });
    aba.getRange(1, 1, 1, titulos.length).setValues([titulos]).setFontWeight('bold');
    aba.setFrozenRows(1);
    PropertiesService.getScriptProperties()
      .setProperty(propKey, JSON.stringify(cols.map(function (c) { return c.k; })));
  }
  return aba;
}

function chavesDe(propKey, aba) {
  var salvas = JSON.parse(PropertiesService.getScriptProperties().getProperty(propKey) || '[]');
  if (salvas.length) return salvas;
  // fallback: usa o próprio título da coluna como chave
  return aba.getRange(1, 1, 1, Math.max(aba.getLastColumn(), 1)).getValues()[0];
}

function resposta(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

// ============================================================
// CONFERÊNCIA RÁPIDA
// ============================================================

function verStatus() {
  var id = idPlanilha();
  if (!id) { Logger.log('Nenhuma planilha criada ainda. Rode criarPlanilha().'); return; }
  var ss = SpreadsheetApp.openById(id);
  Logger.log('Planilha: ' + ss.getUrl());
  [ABA_CONSOLIDADO, ABA_CRIATIVOS].forEach(function (nome) {
    var aba = ss.getSheetByName(nome);
    Logger.log(nome + ': ' + (aba ? Math.max(0, aba.getLastRow() - 1) + ' linha(s)' : 'não existe'));
  });
}
