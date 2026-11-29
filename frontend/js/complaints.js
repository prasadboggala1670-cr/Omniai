function complaintCard(complaint) {
  const card = document.createElement("article");
  card.className = "complaint-card";
  const top = document.createElement("div");
  top.className = "complaint-top";
  const title = document.createElement("h3");
  title.textContent = complaint.title;
  const badge = document.createElement("span");
  badge.className = "badge";
  badge.textContent = complaint.status.replaceAll("_", " ");
  top.append(title, badge);
  const description = document.createElement("p");
  description.textContent = complaint.description;
  const meta = document.createElement("div");
  meta.className = "complaint-meta";
  [
    `Category: ${complaint.category}`,
    `Department: ${complaint.department || "Pending assignment"}`,
    `Filed: ${new Date(complaint.createdAt).toLocaleDateString()}`
  ].forEach(value => {
    const item = document.createElement("span");
    item.textContent = value;
    meta.append(item);
  });
  card.append(top, description, meta);
  return card;
}

async function loadComplaints(targetId, limit) {
  const target = document.getElementById(targetId);
  try {
    const complaints = await Omniai.request("/api/complaints/my");
    const items = typeof limit === "number" ? complaints.slice(0, limit) : complaints;
    target.replaceChildren();
    if (!items.length) {
      const empty = document.createElement("p");
      empty.className = "empty-state";
      empty.textContent = "No complaints yet. Submit a report to get started.";
      target.append(empty);
      return;
    }
    items.forEach(item => target.append(complaintCard(item)));
  } catch (error) {
    Omniai.showMessage(target, error.message, true);
  }
}

document.addEventListener("DOMContentLoaded", () => {
  const form = document.getElementById("complaint-form");
  if (!form) return;
  if (!Omniai.requireRole("VILLAGER")) return;
  const message = document.getElementById("form-message");
  form.addEventListener("submit", async event => {
    event.preventDefault();
    const values = new FormData(form);
    const button = form.querySelector("button[type=submit]");
    button.disabled = true;
    Omniai.showMessage(message, "Submitting your report…");
    try {
      const complaint = await Omniai.request("/api/complaints", {
        method: "POST",
        body: JSON.stringify({
          title: values.get("title"),
          description: values.get("description")
        })
      });
      form.reset();
      Omniai.showMessage(message, `Complaint #${complaint.id} submitted as ${complaint.category}.`);
    } catch (error) {
      Omniai.showMessage(message, error.message, true);
    } finally {
      button.disabled = false;
    }
  });
});

window.addEventListener("DOMContentLoaded", () => {
  const recent = document.getElementById("recent-complaints");
  const mine = document.getElementById("my-complaints");
  if (recent) loadComplaints(recent.id, 3);
  if (mine) loadComplaints(mine.id);
});

Omniai.loadComplaints = loadComplaints;
Omniai.loadRecentComplaints = (targetId, limit) => loadComplaints(targetId, limit);