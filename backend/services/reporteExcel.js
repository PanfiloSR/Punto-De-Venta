'use strict';
const path = require('node:path');
const money = '"$"#,##0.00;[Red]("$"#,##0.00)';
const navy = 'FF002254';
const pale = 'FFE9F1FA';
const colors = ['002254','45A3E5','10B9D0','28A785','F2AA42','8467C9','D65A79','74849B'];
const local = v => new Date(new Date(v).getTime() - 21600000);
const num = v => Number.isFinite(Number(v)) ? Number(v) : 0;
const esc = v => String(v ?? '')
  .replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g, '')
  .replace(/&/g, '&amp;')
  .replace(/</g, '&lt;')
  .replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');

function chartXML(c, i) {
  const n = c.labels.length;
  const formula = (col) => `Reporte!$${col}$${c.start}:$${col}$${c.start + n - 1}`;
  const pts = (xs) => xs.map((x, j) => `<c:pt idx="${j}"><c:v>${esc(x)}</c:v></c:pt>`).join('');
  const cat = `<c:cat><c:strRef><c:f>${formula(c.cat)}</c:f><c:strCache><c:ptCount val="${n}"/>${pts(c.labels)}</c:strCache></c:strRef></c:cat>`;
  const val = `<c:val><c:numRef><c:f>${formula(c.val)}</c:f><c:numCache><c:formatCode>General</c:formatCode><c:ptCount val="${n}"/>${pts(c.values)}</c:numCache></c:numRef></c:val>`;
  const fill = (color) => `<c:spPr><a:solidFill><a:srgbClr val="${color}"/></a:solidFill><a:ln><a:noFill/></a:ln></c:spPr>`;
  const donut = c.kind === 'doughnut';
  const horizontal = c.kind === 'bar';
  const ser = `<c:ser><c:idx val="0"/><c:order val="0"/>${donut ? c.labels.map((_, j) => `<c:dPt><c:idx val="${j}"/>${fill(colors[j % colors.length])}</c:dPt>`).join('') : fill(colors[1])}${cat}${val}</c:ser>`;
  const a = 10000 + i * 2;
  const b = a + 1;
  const axes = `<c:catAx><c:axId val="${a}"/><c:scaling><c:orientation val="${horizontal ? 'maxMin' : 'minMax'}"/></c:scaling><c:delete val="0"/><c:axPos val="${horizontal ? 'l' : 'b'}"/><c:tickLblPos val="low"/><c:txPr><a:bodyPr rot="${horizontal ? 0 : c.labels.length > 12 ? -5400000 : 0}"/><a:lstStyle/><a:p><a:pPr><a:defRPr sz="850"/></a:pPr><a:endParaRPr/></a:p></c:txPr><c:crossAx val="${b}"/><c:crosses val="autoZero"/><c:auto val="1"/><c:lblAlgn val="ctr"/><c:lblOffset val="100"/></c:catAx><c:valAx><c:axId val="${b}"/><c:scaling><c:orientation val="minMax"/></c:scaling><c:delete val="0"/><c:axPos val="${horizontal ? 'b' : 'l'}"/><c:majorGridlines/><c:numFmt formatCode="${c.unit === 'MXN' ? '$#,##0' : '0.##'}" sourceLinked="0"/><c:tickLblPos val="nextTo"/><c:crossAx val="${a}"/><c:crosses val="${horizontal ? 'max' : 'autoZero'}"/><c:crossBetween val="between"/></c:valAx>`;
  const plot = donut
    ? `<c:doughnutChart><c:varyColors val="1"/>${ser}<c:dLbls><c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz="1100" b="1"><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill></a:defRPr></a:pPr><a:endParaRPr lang="es-MX"/></a:p></c:txPr><c:showLegendKey val="0"/><c:showVal val="0"/><c:showCatName val="0"/><c:showSerName val="0"/><c:showPercent val="1"/></c:dLbls><c:firstSliceAng val="270"/><c:holeSize val="60"/></c:doughnutChart>`
    : `<c:barChart><c:barDir val="${horizontal ? 'bar' : 'col'}"/><c:grouping val="clustered"/><c:varyColors val="0"/>${ser}<c:gapWidth val="65"/><c:axId val="${a}"/><c:axId val="${b}"/></c:barChart>${axes}`;
  const titleXml = c.title
    ? `<c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="es-MX" sz="1400" b="1"/><a:t>${esc(c.title)}</a:t></a:r></a:p></c:rich></c:tx><c:overlay val="0"/></c:title><c:autoTitleDeleted val="0"/>`
    : '<c:autoTitleDeleted val="1"/>';
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><c:lang val="es-MX"/><c:chart>${titleXml}<c:plotArea><c:layout/>${plot}</c:plotArea>${donut ? '<c:legend><c:legendPos val="r"/><c:overlay val="0"/></c:legend>' : ''}<c:plotVisOnly val="1"/><c:dispBlanksAs val="zero"/><c:showDLblsOverMax val="0"/></c:chart></c:chartSpace>`;
}

async function insertarGraficas(bytes, charts) {
  if (!charts.length) return Buffer.from(bytes);
  const JSZip = require(require.resolve('jszip', { paths: [require.resolve('exceljs')] }));
  const zip = await JSZip.loadAsync(bytes);
  const drawing = 'xl/drawings/drawing1.xml';
  const rel = 'xl/drawings/_rels/drawing1.xml.rels';
  let draw = await zip.file(drawing).async('string');
  let rels = await zip.file(rel).async('string');
  let types = await zip.file('[Content_Types].xml').async('string');
  const marker = (name, col, row) => `<xdr:${name}><xdr:col>${col}</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>${row}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:${name}>`;
  const close = (xml, tag, insert) => {
    const end = xml.lastIndexOf(`</${tag}>`);
    if (end < 0) throw Error('Estructura XLSX inesperada: ' + tag);
    return xml.slice(0, end) + insert + xml.slice(end);
  };
  charts.forEach((c, j) => {
    const i = j + 1;
    const id = `rIdChart${i}`;
    zip.file(`xl/charts/chart${i}.xml`, chartXML(c, i));
    types = close(types, 'Types', `<Override PartName="/xl/charts/chart${i}.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/>`);
    rels = close(rels, 'Relationships', `<Relationship Id="${id}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart" Target="../charts/chart${i}.xml"/>`);
    draw = close(draw, 'xdr:wsDr', `<xdr:twoCellAnchor>${marker('from', c.left, c.row - 1)}${marker('to', c.right, c.row - 1 + c.height)}<xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="${100 + i}" name="Gráfica ${i}"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" x="0" y="0"/><a:ext xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" cx="0" cy="0"/></xdr:xfrm><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:id="${id}"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>`);
  });
  zip.file(drawing, draw);
  zip.file(rel, rels);
  zip.file('[Content_Types].xml', types);
  return zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE' });
}

function tendencia(d) {
  const start = new Date(d.desde).getTime();
  const end = new Date(d.hasta).getTime();
  const hour = 3600000;
  const day = 24 * hour;
  const daily = d.periodo === 'dia';
  const step = daily ? hour : day;
  const rows = [];
  for (let t = start; t < end; t += step) {
    const dt = local(t);
    rows.push({ t, label: daily ? String(dt.getUTCHours()).padStart(2, '0') + ':00' : dt.toISOString().slice(0, 10), total: 0, cobrado: 0, n: 0 });
  }
  for (const v of d.registros) {
    const idx = Math.floor((new Date(v.fecha).getTime() - start) / step);
    if (!rows[idx]) continue;
    rows[idx].total += num(v.total);
    rows[idx].n += 1;
    if (String(v.estado).toLowerCase() === 'pagado') rows[idx].cobrado += num(v.total);
  }
 if(daily){const visible=rows.filter(r=>local(r.t).getUTCHours()>=7&&local(r.t).getUTCHours()<=22);const others=rows.filter(r=>!visible.includes(r));if(others.some(r=>r.n))visible.push({label:'Fuera de horario',total:others.reduce((s,r)=>s+r.total,0),cobrado:others.reduce((s,r)=>s+r.cobrado,0),n:others.reduce((s,r)=>s+r.n,0)});return visible;}
  return rows;
}

async function crearExcel(d) {
  const ExcelJS = require('exceljs');
  const wb = new ExcelJS.Workbook();
  wb.creator = 'Punto de Venta';
  const sh = wb.addWorksheet('Reporte', {
    views: [{ showGridLines: false, zoomScale: 85 }],
    pageSetup: { orientation: 'landscape', paperSize: 9, fitToPage: true, fitToWidth: 1, fitToHeight: 0 },
  });
  const widths = [18, 18, 18, 16, 16, 16, 3, 18, 18, 18, 16, 16, 16];
  widths.forEach((w, i) => { sh.getColumn(i + 1).width = w; });
  sh.properties.defaultRowHeight = 19;
  const charts = [];

  function cell(r, c, value, { end = c, fill, bold = false, size = 11, align = 'left', fmt, wrap = false, color = 'FF24364B' } = {}) {
    if (end > c) sh.mergeCells(r, c, r, end);
    const x = sh.getCell(r, c);
    x.value = value;
    x.font = { name: 'Calibri', size, bold, color: { argb: color } };
    x.alignment = { horizontal: align, vertical: 'middle', wrapText: wrap };
    if (fill) x.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: fill } };
    if (fmt) x.numFmt = fmt;
    return x;
  }

  function tableAt(startRow, startCol, cols, items, opts = {}) {
    const { banded = true, rowHeight = 23 } = opts;
    let c = startCol;
    for (const h of cols) {
      cell(startRow, c, h.name, { end: c + h.span - 1, fill: 'FF3979B5', bold: true, color: 'FFFFFFFF', wrap: true, align: h.numeric ? 'right' : 'left' });
      c += h.span;
    }
    sh.getRow(startRow).height = 24;
    let r = startRow + 1;
    for (const vals of items) {
      let cc = startCol;
      for (let i = 0; i < cols.length; i++) {
        const h = cols[i];
        cell(r, cc, vals[i] ?? '', {
          end: cc + h.span - 1,
          fill: banded ? ((r - (startRow + 1)) % 2 === 0 ? pale : 'FFFFFFFF') : undefined,
          align: h.fmt || h.numeric ? 'right' : 'left',
          fmt: h.fmt,
          wrap: true,
        });
        cc += h.span;
      }
      sh.getRow(r).height = rowHeight;
      r += 1;
    }
    return { start: startRow + 1, end: r - 1 };
  }

  const logo = wb.addImage({ filename: path.join(__dirname, '../assets/logo_reportes.png'), extension: 'png' });
  sh.addImage(logo, { tl: { col: 0.15, row: 0.15 }, ext: { width: 58, height: 58 } });
  cell(1, 2, 'PUNTO DE VENTA', { end: 13, bold: true, size: 21, color: navy }); sh.getRow(1).height = 30;
  cell(2, 2, 'Reporte financiero', { end: 13, bold: true, size: 14, color: navy }); sh.getRow(2).height = 22;
  cell(3, 2, `${d.periodo.toUpperCase()} · ${local(d.desde).toISOString().slice(0, 10)} al ${local(new Date(d.hasta).getTime() - 1).toISOString().slice(0, 10)} · MXN`, { end: 13, size: 11 }); sh.getRow(3).height = 22;

  const section = (r,c,end,title) => cell(r,c,title,{end,fill:navy,bold:true,size:13,color:'FFFFFFFF'});
  const sum = d.resumen;
  section(5,1,6,'01   Resumen ejecutivo');
  const resumen = tableAt(6,1,[{name:'Descripción',span:4},{name:'Valor',span:2}], [
    ['Movimientos',sum.ventas],['Ventas facturadas',sum.total_facturado],['Importe cobrado',sum.ingresos_cobrados],['Pendiente de cobro',sum.cobros_pendientes],['Utilidad bruta estimada',sum.utilidad_bruta_estimada_cobrada],['Ventas pagadas sin costo',sum.ventas_pagadas_sin_costo]]);
  for(let r=resumen.start+1;r<=resumen.start+4;r++)sh.getCell(r,5).numFmt=money;
  function donut(r,title,items){
    section(r,8,13,title);
    const tab=tableAt(r+1,8,[{name:'Concepto',span:3},{name:'Importe (MXN)',span:2,fmt:money},{name:'Mov.',span:1,numeric:true}],items.map(x=>[x.nombre,x.total,x.cantidad]));
    let next=tab.end+2;
    if(items.some(x=>num(x.total)>0)&&items.every(x=>num(x.total)>=0)){
      charts.push({kind:'doughnut',title:'',unit:'MXN',cat:'H',val:'K',start:tab.start,labels:items.map(x=>x.nombre),values:items.map(x=>num(x.total)),row:next,left:7,right:13,height:13});
      next+=14;
    }
    return next;
  }
  let right=donut(5,'03   Métodos de pago',d.metodos_pago||[]);
  right=donut(right,'Tipos de venta',d.tipos_venta||[]);
  let left=resumen.end+3;
  section(left,1,6,'02   Evolución de ventas');
  const ts=tendencia(d);
  const evol=tableAt(left+1,1,[{name:d.periodo==='dia'?'Hora':'Día',span:2},{name:'Mov.',span:1,numeric:true},{name:'Facturado',span:2,fmt:money},{name:'Cobrado',span:1,fmt:money}],ts.map(x=>[x.label,x.n,x.total,x.cobrado]));
  left=evol.end+2;
  if(ts.length){charts.push({kind:'column',title:'Ventas facturadas (MXN)',unit:'MXN',cat:'A',val:'D',start:evol.start,labels:ts.map(x=>x.label),values:ts.map(x=>x.total),row:left,left:0,right:6,height:18});left+=19;}
  const lower=Math.max(left,right)+2;
  section(lower,1,6,'04   Productos más vendidos');
  const products=d.top_productos||[];
  const ptab=tableAt(lower+1,1,[{name:'Producto',span:3},{name:'Unidades',span:1,numeric:true},{name:'Importe',span:2,fmt:money}],products.map(x=>[x.nombre,x.unidades,x.total]));
  left=ptab.end+2;
  if(products.length){const height=Math.max(14,products.length+5);charts.push({kind:'bar',title:'Productos por cantidad vendida',unit:'Unidades',cat:'A',val:'D',start:ptab.start,labels:products.map(x=>x.nombre),values:products.map(x=>num(x.unidades)),row:left,left:0,right:6,height});left+=height+1;}
  section(lower,8,13,'05   Ventas por usuario');
  const users=tableAt(lower+1,8,[{name:'Usuario',span:3},{name:'Mov.',span:1,numeric:true},{name:'Facturado',span:2,fmt:money}],(d.ventas_por_vendedor||[]).map(x=>[x.nombre,x.cantidad,x.total]));
  right=users.end+3;
  section(right,8,13,'06   Detalle de movimientos');
  const detail=tableAt(right+1,8,[{name:'Fecha local',span:1,fmt:'dd/mm/yyyy hh:mm'},{name:'Cliente / tipo',span:1},{name:'Estado / método',span:1},{name:'Total',span:1,fmt:money},{name:'Productos',span:2}],d.registros.map(v=>[local(v.fecha),`${v.cliente||''} · ${v.origen||''}`,`${v.estado||''} · ${v.metodo||''}`,v.total,v.productos]),{rowHeight:48});
  const footer=Math.max(left,detail.end)+3;
  cell(footer, 1, 'Criterios: importes por fecha de creación; cobrado = estatus Pagado, no flujo de caja. Utilidad estimada de ventas pagadas con costo registrado; no incluye gastos, impuestos ni devoluciones. Los costos pueden ser actuales. MXN.', { end: 13, wrap: true, size: 10 });
  sh.getRow(footer).height = 44;
  sh.pageSetup.printArea = `A1:M${footer}`;
  return insertarGraficas(await wb.xlsx.writeBuffer(), charts);
}

module.exports = { crearExcel, tendencia, chartXML };
