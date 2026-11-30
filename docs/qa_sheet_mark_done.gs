// Marks the fixed Partner app rows of "All Issues": DONE (green), or RETEST
// (yellow) where the fix still has to be proved against the Live server.
// Use: open the sheet > Extensions > Apps Script > paste this > Run.
//
// DONE = fixed in the partner app code (29 Nov 2026). Not yet retested on a
// phone.
function markPartnerRowsDone() {
  const done = [
    // Critical
    'S5', 'S10', 'T13', 'KYC-01',
    // High
    'S7', 'A1', 'A2', 'A13', 'X5', 'X6', 'D3', 'T1', 'T3', 'T16',
    'CV-03', 'CV-05', 'PN-01', 'KYC-02', 'AV-02', 'AV-04',
    // Medium
    'A8', 'A14', 'A25', 'X7', 'X11', 'Y6', 'S13', 'T18', 'PN-02', 'AV-05',
    // Low
    'A16', 'A29', 'M10', 'T17', 'AV-01', 'AV-07', 'PP-02',
  ];
  // M5: server must send stop ids. S3: server must send the pickup time.
  // M8: likely cause fixed. A24, Y7: check the real wallet entry.
  const retest = ['M5', 'S3', 'M8', 'A24', 'Y7'];

  const sheet = SpreadsheetApp.getActiveSpreadsheet().getSheetByName('All Issues');
  const rows = sheet.getDataRange().getValues();
  const header = rows[0];
  const idCol = header.indexOf('ID');
  const statusCol = header.indexOf('Status');
  if (idCol < 0 || statusCol < 0) throw new Error('ID or Status column not found');

  const styles = {
    'DONE': ['#b7e1cd', '#0b5d1e'],
    'RETEST': ['#fff2cc', '#7f6000'],
  };
  const wanted = new Map([
    ...done.map((id) => [id, 'DONE']),
    ...retest.map((id) => [id, 'RETEST']),
  ]);
  const total = wanted.size;
  for (let r = 1; r < rows.length; r++) {
    const id = String(rows[r][idCol]).trim();
    const status = wanted.get(id);
    if (!status) continue;
    const [background, text] = styles[status];
    sheet.getRange(r + 1, statusCol + 1)
      .setValue(status)
      .setBackground(background)
      .setFontColor(text)
      .setFontWeight('bold');
    wanted.delete(id);
  }
  Logger.log('Marked ' + (total - wanted.size) + ' of ' + total);
  if (wanted.size) Logger.log('Not found: ' + Array.from(wanted.keys()).join(', '));
}
