/**
 * ============================================================
 * EVOSOLAR — Recebedor de leads do formulário → Google Sheets
 * ============================================================
 *
 * COMO PUBLICAR (5 minutos, uma única vez)
 *
 * 1. Abra script.google.com com a conta marketing@evosolar.com.br
 * 2. Novo projeto > apague o conteúdo > cole este arquivo inteiro
 * 3. Troque o TOKEN abaixo por uma senha sua (qualquer texto)
 * 4. Salve. Rode a função  criarPlanilha()  uma vez
 *    - autorize quando pedir (é a sua própria conta)
 *    - o ID da planilha aparece nos Registros e já fica salvo
 * 5. Implantar > Nova implantação > tipo: App da Web
 *    - Executar como:            Eu
 *    - Quem pode acessar:        Qualquer pessoa
 *    - Implantar > copie a URL que termina em /exec
 * 6. Me mande essa URL e o TOKEN que eu fixo no formulário
 *
 * IMPORTANTE: a cada alteração neste código, use
 * Implantar > Gerenciar implantações > editar > Nova versão.
 * Sem isso a URL continua servindo o código antigo.
 */

var TOKEN = 'troque-esta-senha';
var NOME_ABA = 'Leads';

// ============================================================
// RECEBE OS LEADS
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

    var leads = body.leads || [];
    if (!leads.length) return resposta({ ok: true, gravados: 0, repetidos: 0 });

    var aba = abaLeads(body.cols);
    var cols = colunasAtuais(aba);

    // deduplicação: coluna ID (A) já existente
    var jaTem = {};
    var ultima = aba.getLastRow();
    if (ultima > 1) {
      aba.getRange(2, 1, ultima - 1, 1).getValues().forEach(function (r) {
        if (r[0]) jaTem[String(r[0])] = true;
      });
    }

    var novas = [], repetidos = 0;

    leads.forEach(function (lead) {
      var id = String(lead._id || '');
      if (!id || jaTem[id]) { repetidos++; return; }
      jaTem[id] = true;

      var linha = cols.map(function (c) {
        if (c.k === '_id') return id;
        if (c.k === '_ts') return lead._ts || '';
        var v = lead[c.k];
        return (v === undefined || v === null) ? '' : v;
      });
      novas.push(linha);
    });

    if (novas.length) {
      aba.getRange(aba.getLastRow() + 1, 1, novas.length, cols.length).setValues(novas);
    }

    return resposta({ ok: true, gravados: novas.length, repetidos: repetidos });

  } catch (err) {
    return resposta({ ok: false, error: String(err) });
  } finally {
    lock.releaseLock();
  }
}

// teste de conexão usado pelo botão "Só testar" do formulário
function doGet() {
  return resposta({ ok: true, servico: 'evosolar-leads', planilha: !!idPlanilha() });
}

// ============================================================
// PLANILHA
// ============================================================

function criarPlanilha() {
  var ss = SpreadsheetApp.create('Leads · Qualificação Tráfego Pago — Evosolar');
  PropertiesService.getScriptProperties().setProperty('SHEET_ID', ss.getId());
  var aba = ss.getSheets()[0];
  aba.setName(NOME_ABA);
  Logger.log('=========================================');
  Logger.log('Planilha criada: ' + ss.getUrl());
  Logger.log('ID salvo nas propriedades do script.');
  Logger.log('Agora faça: Implantar > Nova implantação > App da Web.');
  Logger.log('=========================================');
}

function idPlanilha() {
  return PropertiesService.getScriptProperties().getProperty('SHEET_ID');
}

function abaLeads(colsDoForm) {
  var id = idPlanilha();
  if (!id) throw new Error('rode criarPlanilha() primeiro');

  var ss = SpreadsheetApp.openById(id);
  var aba = ss.getSheetByName(NOME_ABA) || ss.insertSheet(NOME_ABA);

  // primeira gravação: escreve o cabeçalho que o formulário mandou
  if (aba.getLastRow() === 0 && colsDoForm && colsDoForm.length) {
    var titulos = colsDoForm.map(function (c) { return c.l; });
    aba.getRange(1, 1, 1, titulos.length).setValues([titulos]).setFontWeight('bold');
    aba.setFrozenRows(1);
    PropertiesService.getScriptProperties()
      .setProperty('COLS', JSON.stringify(colsDoForm.map(function (c) { return c.k; })));
  }
  return aba;
}

function colunasAtuais(aba) {
  var chaves = JSON.parse(PropertiesService.getScriptProperties().getProperty('COLS') || '[]');
  var titulos = aba.getRange(1, 1, 1, Math.max(aba.getLastColumn(), 1)).getValues()[0];
  return titulos.map(function (t, i) { return { l: t, k: chaves[i] || t }; });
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
  var aba = ss.getSheetByName(NOME_ABA);
  Logger.log('Planilha: ' + ss.getUrl());
  Logger.log('Leads gravados: ' + Math.max(0, aba.getLastRow() - 1));
  Logger.log('Colunas: ' + aba.getLastColumn());
}
