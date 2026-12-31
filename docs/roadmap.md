# Roadmap

Not built yet, and what each needs.

| Feature | Status | What it needs |
| --- | --- | --- |
| Online payment | Diners pay staff by cash, card or mobile money; staff record it | A merchant account with a provider that serves your countries, then a server function to start payments and a signed webhook to confirm them. Never trust the app to report a payment |
| Subscription billing | Plans are enforced; an operator changes them in SQL | A billing provider and a webhook that updates `organizations.plan_code` |
| Push notifications | Notifications appear inside the app only | A Firebase project, device tokens, and a function triggered by new `notifications` rows |
| Invitation emails | Invitations appear in the invitee's account | An email provider and a function |
| Operator dashboard | SQL editor | A platform-admin role and screens |
| Console in other languages | English only | Move console text to the ARB files |
| Logo upload | `logo_url` exists but is not shown | An upload field and a place in the menu header |
| Image clean-up | Replaced photos stay in storage | A scheduled function |
| Several menus per restaurant | One menu with sections | Schedules such as breakfast and dinner |
| Dish recommendations, chat with staff, delivery, AR previews | Ideas from the first README | Demand from real restaurants first |
