// Sorts the open-source page's project list. The markup (layouts/open-source.html)
// holds every fact: each radio's value names the data attribute to sort by, its
// data-direction the order and its data-status what to announce. The chosen sort
// lives in ?sort= so a sorted view can be linked; the default leaves the URL bare.
(function () {
  "use strict";

  var list = document.getElementById("contributions");
  var group = document.querySelector('.sort[aria-controls="contributions"]');
  var status = document.getElementById("sort-status");
  if (!list || !group || !status) return;

  var inputs = Array.prototype.slice.call(group.querySelectorAll('input[name="sort"]'));
  // The server's order is the tie-breaker: Array.prototype.sort is stable.
  var serverOrder = Array.prototype.slice.call(list.children);
  var defaultInput = inputs.filter(function (input) { return input.defaultChecked; })[0];
  var collator = new Intl.Collator(undefined, { numeric: true, sensitivity: "base" });
  var reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

  function inputFor(key) {
    return inputs.filter(function (input) { return input.value === key; })[0];
  }

  function compare(key, direction) {
    var sign = direction === "asc" ? 1 : -1;
    return function (a, b) {
      var x = a.dataset[key];
      var y = b.dataset[key];
      var result = collator.compare(x, y);
      return sign * result;
    };
  }

  function reorder(input) {
    var sorted = serverOrder.slice().sort(compare(input.value, input.dataset.direction));
    list.replaceChildren.apply(list, sorted);
    list.dataset.sort = input.value;
  }

  function show(input) {
    // A view transition slides each row to its new place; without one, or when the
    // visitor asks for less motion, the list simply redraws.
    if (!document.startViewTransition || reduceMotion.matches) {
      reorder(input);
      return;
    }
    document.startViewTransition(function () { reorder(input); });
  }

  function remember(input) {
    var url = new URL(window.location.href);
    if (input === defaultInput) url.searchParams.delete("sort");
    else url.searchParams.set("sort", input.value);
    window.history.replaceState(window.history.state, "", url);
  }

  // Set the checked radio explicitly: browsers restore form state on reload, which
  // could otherwise disagree with the URL.
  var requested = new URL(window.location.href).searchParams.get("sort");
  var initial = inputFor(requested) || defaultInput;
  initial.checked = true;
  if (initial !== defaultInput) reorder(initial);

  group.addEventListener("change", function (event) {
    var input = event.target;
    show(input);
    remember(input);
    status.textContent = input.dataset.status;
  });
})();
