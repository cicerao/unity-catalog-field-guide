# 4. Databricks Apps

A Databricks App is a web application that runs inside the workspace: Streamlit, Dash, Gradio, Flask, or Node. It sits next to the data, signs users in with the workspace's own login, and reaches SQL warehouses, model endpoints, and Genie without credentials leaving the platform.

## What the business gets

An app shortens the distance between seeing a number and acting on it. With a dashboard, a person reads the number and then opens another system to do something about it: file a request, correct a record, ask for a maintenance window. An app puts that step on the same screen, under the same login.

The request is recorded next to the data, so there is a trail of who asked and who approved. And because the app reads through the catalog, one screen can serve a whole operation while each person sees only the sites and rows their role allows. Nobody has to build and maintain a copy of the screen per department.

## When an app is the right answer

- People need to do something a dashboard cannot: enter data, approve a request, trigger a job, talk to an agent.
- The audience already has Databricks identities.
- The app is a front end. The work happens in a warehouse, a job, or a model endpoint.

## When it is not

- The audience is outside the company or outside the workspace.
- The app needs to process data itself. App compute is sized for rendering a screen, and heavy work belongs in a warehouse or a job.
- A dashboard or a Genie Agent already does the job. An app is code that someone has to maintain.

I evaluated Databricks Apps for a real use case and we chose a Python and HTML application instead. The reason was ordinary: that stack was more flexible for what the screen had to do, and more familiar to us. For an audience entirely inside the workspace I would look at the app first today, because user authorization lets the catalog do the access control that an outside application has to write for itself.

## The decision that matters: who does the app run as

An app has two identities available, and choosing between them is the main design decision.

**App authorization.** Every app gets its own service principal, created with the app. Queries run as that principal. Every user of the app sees what the principal can see.

**User authorization**, also called on behalf of user. Databricks forwards the signed in user's token to the app in the `x-forwarded-access-token` header. Queries run as the user. Row filters and column masks apply exactly as they would in a notebook, and a change to a policy takes effect on the next request.

| | App authorization | User authorization |
|---|---|---|
| Queries run as | The app's service principal | The signed in user |
| Row filters and masks | The same result for everyone | Applied per user |
| Use it for | Shared reference data, the app's own configuration and logs, background work | Any data with per user rules |
| The risk | The app becomes a way around the catalog | The app can act as the user, so the scopes it requests must be minimal |

Most real apps use both: the user's identity for the data, and the service principal for the app's own housekeeping.

```python
import streamlit as st
from databricks import sql
from databricks.sdk.core import Config

cfg = Config()
user_token = st.context.headers.get("x-forwarded-access-token")

with sql.connect(server_hostname=cfg.host, http_path=WAREHOUSE_HTTP_PATH, access_token=user_token) as conn:
    with conn.cursor() as cur:
        # Runs as the person looking at the screen. The catalog decides which rows come back.
        cur.execute("SELECT site, sum(dry_tons) FROM prod.operations.production WHERE production_day = :day GROUP BY site",
                    {"day": selected_day})
```

## Do

- Use user authorization whenever the data behind the app has row or column rules.
- Request the smallest set of scopes. `sql` if the app only queries. Each scope is something the app may do in the user's name.
- Give the app's service principal only what its own tasks need: `CAN USE` on one warehouse, `SELECT` on its own tables.
- Declare the warehouse, secrets, and endpoints as app resources, and reference secrets by name. Never put a secret value in an environment variable or in the repository.
- Parameterize every query. An internal app is still a place where someone types text that reaches SQL.
- Log who did what, in a structured form, to a table. The platform audit log shows the query. Only the app knows the button.
- Pin dependencies, keep startup light, and separate development and production into different workspaces.
- Deploy with bundles, from the same repository and review process as the pipelines.

## Avoid

- Running everything as the service principal and filtering rows in application code. You have rebuilt access control in a place nobody audits, and it will drift from the catalog.
- Granting the service principal broad `SELECT` "so the app works". That grant is now the app's attack surface.
- Printing or logging the user's token. Not in an error handler, not in debug mode.
- Caching query results in a way that is shared between users. A cache keyed only by the query will show one user's rows to the next.
- Processing data in the app's memory. Push the work to the warehouse and bring back what the screen needs.
- Using the forwarded user token against a warehouse in another workspace. It is only valid in the workspace where the app runs.

## An agent inside an app

The same choice applies when the app hosts an agent. If the agent's tools run as the service principal, the agent answers every user from the same data. If the data has per user rules, pass the user's identity through to the tools, and keep the service principal for the agent's own state.

My [field-analytics-assistant](https://github.com/cicerao/field-analytics-assistant) is a small example of the structure: a Streamlit screen ready to deploy as a Databricks App, where the role decides what each call may read and the model never chooses its own role. In that sample the role comes from a selector. In a workspace it would come from the forwarded user identity.

## Sources

- [Configure authorization in a Databricks app](https://docs.databricks.com/aws/en/dev-tools/databricks-apps/auth)
- [Best practices for Databricks Apps](https://docs.databricks.com/aws/en/dev-tools/databricks-apps/best-practices)
- [Authentication for AI agents](https://docs.databricks.com/aws/en/agents/custom-agents/agent-authentication)
