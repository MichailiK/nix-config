"use strict";

const HOST = "test.ech.michai.li";

const box = document.getElementById("test");
const section = box.closest(".test");
const result = document.getElementById("result");
const details = document.getElementById("details");

// Leaving the page aborts the request, don't flash an error while it unloads
let leaving = false;
addEventListener("beforeunload", () => {
  leaving = true;
});

function show(state, message, ...detail) {
  section.classList.remove("yes", "no", "error");
  section.classList.add(state);
  result.textContent = message;
  details.replaceChildren(...detail);
}

function showError(message, error) {
  const code = document.createElement("code");
  code.textContent = error.message;
  setTimeout(
    () => show("error", "Couldn't test ECH.", `${message}: `, code),
    leaving ? 3_000 : 0,
  );
}

// Keep in sync with test.html
function describe(connection) {
  const protocol = connection.protocol.replace(/\.0$/, "");
  const ip = connection.server_address.includes(":") ? "IPv6" : "IPv4";
  const tls = connection.tls.replace("tls", "TLS ");
  const retry = connection.hello_retry ? " after a retry" : "";
  const parameters = [connection.cipher_suite, `key exchange ${connection.key_exchange}${retry}`];
  if (connection.resumed) {
    parameters.push("resumed session");
  }
  return `Connection details: ${protocol} over ${ip}, ${tls} (${parameters.join(", ")}).`;
}

async function test() {
  box.hidden = false;

  let response;
  try {
    response = await fetch(`https://${HOST}/json`, {
      cache: "no-store",
      signal: AbortSignal.timeout(5_000),
    });
  } catch (error) {
    showError(`Failed to connect to ${HOST}`, error);
    return;
  }

  let connection, description;
  try {
    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`);
    }
    connection = await response.json();
    description = describe(connection);
  } catch (error) {
    showError(`${HOST} sent an unexpected response`, error);
    return;
  }

  if (connection.ech === true) {
    show("yes", "Your browser uses ECH.", description);
  } else {
    show("no", "Your browser didn't use ECH.", description);
  }
}

test();
