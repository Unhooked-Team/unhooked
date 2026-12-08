(function () {
  var out = ['path ' + location.pathname];
  var inputs = document.querySelectorAll('input');
  for (var i = 0; i < inputs.length; i++) {
    var e = inputs[i];
    out.push(['input', 'type=' + e.type, 'name=' + e.name, 'autocomplete=' + e.getAttribute('autocomplete'),
      'aria=' + e.getAttribute('aria-label'), 'inForm=' + !!e.form, 'formId=' + (e.form ? e.form.id : '')].join(' '));
  }
  out.push('forms ' + document.querySelectorAll('form').length);
  return out.join('\n');
})();
