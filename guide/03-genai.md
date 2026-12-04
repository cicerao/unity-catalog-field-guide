# 3. GenAI on governed data

Every GenAI feature is a new way to read your data. The governance question is always the same: when this thing answers, whose permissions did it use?

The answer is different for each feature. This chapter goes through them one by one.

## What the business gets

Most of this chapter is about what can go wrong, so here is what goes right first.

The gain I have measured is time to an answer. On the HR assistant described in the README, a question that used to take three to four days came back in under a minute, and people asked more than 200 of them a week. Those questions already existed. People had stopped asking them because the wait was longer than the decision could hold.

The second gain is reach. A dashboard answers the questions someone planned for. A supervisor's real question is usually one step past it: why this shift was lower, or what the week looks like with this forecast. An assistant on governed tables lets that person ask in their own words and get the number from the same definition the dashboard uses.

Both gains end with the first wrong number, which is why the rest of the chapter is about permissions and definitions. And where the question is the same every morning, a dashboard is cheaper to run and faster to read. I use a model where the questions vary and the person cannot wait for an analyst.

## The map

| Feature | What it is | Whose permissions apply |
|---|---|---|
| Genie Agent | Natural language questions over tables, answered with SQL | The person asking. Row filters and column masks apply per user |
| AI Search index | Semantic and keyword search over text from a table | Whoever may query the index. Row filters and masks on the source table are not applied |
| Agent tools as Unity Catalog functions | A SQL or Python function the agent may call | Whoever the agent runs as. The function needs `EXECUTE` |
| MCP servers | Tools exposed to agents over a standard protocol, managed, external, or your own | Unity Catalog permissions, with Unity Gateway controlling access and credentials |
| Unity Gateway | One entry point to models and tools, with rate limits, guardrails, and usage tracking | Policies on the gateway |
| A custom agent in a Databricks App | Your code, calling models and tools | The app's service principal, or the user, depending on how you build it. See chapter 4 |

## Genie Agents

A Genie Agent turns a question into SQL over the tables you gave it. Data access is evaluated with each user's own Unity Catalog permissions, so two people asking the same question can correctly get different answers. The author's warehouse credentials are embedded so users do not need access to the warehouse itself.

That is the good news, and it only holds if chapter 2 is done. Genie enforces the rules that exist. It does not invent the ones you skipped.

The harder problem with Genie is meaning. I ran Genie on three domains: production, HR, and forestry. What I learned building assistants on that kind of data, on Databricks and on Snowflake, is that the first wrong answer is rarely a permissions problem. It is usually a word that two departments use differently.

### Do

- Start with five tables or fewer, for one audience and one topic. An agent supports up to 50 tables, and you should not go near that.
- Put the business rules in SQL: example queries for the common questions, SQL expressions or metric views for the metrics, and functions for the answers that must never vary. An answer produced by a function you registered is labeled as trusted.
- Have a domain expert who writes SQL curate the agent. It is an analyst's job, with an engineer's review.
- Write column descriptions by hand, or review every generated one. A wrong description is worse than none.
- Build a benchmark from real questions and their correct SQL, and run it after every change to the instructions. That is the evaluation set, and without it you are tuning by anecdote.
- Read the monitoring tab every week. The questions people ask are the backlog.
- Version the agent as code and promote it between environments like everything else.

### Avoid

- One agent for the whole company. Broad scope is the most common reason a Genie Agent gives bad answers.
- Defining a metric in a text instruction. "Revenue excludes cancelled orders" belongs in a SQL expression, where it is executed, and not in a paragraph the model may or may not weigh.
- Long instruction lists. They conflict with each other and they lose strength in long conversations.
- Pointing Genie at raw or silver tables. It will find a way to answer, and the answer will be wrong in ways that look right.
- Shipping without the benchmark because the demo went well.

## AI Search and the rule that does not carry over

AI Search, formerly Vector Search, builds an index from a table so that an agent can retrieve passages by meaning. The index is an object in Unity Catalog, with its own grants. I used it, together with Model Serving, on a forestry management system, to answer questions about the system and to support analysis.

Here is the trap, and it is in the documentation in plain words:

- A tag based policy on the source table does not apply to the index. The index syncs every row, and it does not enforce row filters or column masks at query time.
- A table with a table level row filter or column mask cannot be used to build an index at all.

So the HR documents table can have a perfect row filter, and an index built from the same content will hand any passage to anyone who can query the index.

What I do about it:

1. **Decide the audience of an index before building it.** An index has one audience. If managers and employees may read different documents, that is two indexes, each built from a view or table that already contains only what that audience may read, with grants to match.
2. **Leave sensitive columns out of the sync.** The index lets you choose the columns. A masked column should not be in it.
3. **Carry the access attribute as metadata and filter at query time, in code you control.** For example a `department` column on each chunk, and a filter on every query that comes from the caller's verified group membership. Never from the prompt.
4. **Test it as the wrong person.** The evaluation set needs cases where the right result is nothing.

Point 4 is the one people skip. My [hr-policy-rag](https://github.com/cicerao/hr-policy-rag) repository is built around it: access is applied before anything is ranked, and there are test cases where a role must get no passage back.

## Agents and their tools

An agent is a model with tools. On Databricks a tool is usually one of these: a Unity Catalog function, a Genie Agent, an AI Search index, or an MCP server. Each is a securable with grants, which is the whole point. The catalog that governs the tables also governs what an agent is able to do.

### Do

- Give the agent narrow tools that return answers. `get_headcount(cost_center, month)` is a tool. `run_sql(query)` is a liability.
- Put the business rule inside the tool. The model should choose the tool and the arguments, and the arithmetic should happen in SQL.
- Run the agent with the user's identity when the data has per user rules. If it runs as a service principal, that principal's access is every user's access.
- Treat everything that reaches the model from a table, a document, or a tool result as untrusted input. A text column can contain an instruction.
- Make actions wait for a person. A tool that changes something creates a request, and a human approves it.
- Route model calls through Unity Gateway, so that rate limits, guardrails, and usage per team are in one place and in `system.ai_gateway.usage`.

### Avoid

- A general SQL tool with a broad grant. It turns every prompt injection into a data leak.
- Letting the model pick its own role, tenant, or cost center from the conversation. Scope comes from the authenticated session.
- Putting secrets, connection strings, or personal data in prompts or traces. Traces are data too, and they are stored.
- One service principal shared by several agents. When something goes wrong, the audit log cannot tell you which one did it.

## Evaluation

An agent without an evaluation set is a demo.

The method is the same one I use outside Databricks, and MLflow gives it a home on the platform:

1. Collect real questions with known correct answers. Compute the expected values from the source data with code that shares nothing with the agent.
2. Add the cases that should be refused or return nothing.
3. Score every change against the set before it ships: with `mlflow.genai.evaluate()`, using scorers that are either code checks or model judges.
4. Run the same scorers on a sample of production traffic, and turn the failures into new cases.

Code checks first. "The number in the answer equals the expected number" is a better test than a model's opinion of the answer. Use model judges for what code cannot check, such as whether an answer is grounded in the retrieved passages.

## The order I build in

1. Definitions, with an owner for each one.
2. Access rules in the catalog.
3. Gold tables or metric views that implement the definitions.
4. The evaluation set.
5. Only then the Genie Agent, the index, or the custom agent.

Teams that start at step 5 spend the next three months doing steps 1 to 4 under pressure, with users already watching the wrong answers.

## Sources

- [Set up and manage a Genie Agent](https://docs.databricks.com/aws/en/genie/set-up)
- [Curate an effective Genie Agent](https://docs.databricks.com/aws/en/genie/best-practices)
- [Databricks AI Search](https://docs.databricks.com/aws/en/ai-search/ai-search)
- [Requirements, quotas, and limitations for row filter and column mask policies](https://docs.databricks.com/aws/en/data-governance/unity-catalog/abac/requirements)
- [Agent Bricks and GenAI capabilities](https://docs.databricks.com/aws/en/agents/gen-ai-capabilities)
- [MCPs and agent tools](https://docs.databricks.com/aws/en/agents/mcp-tools/)
- [Evaluate and monitor GenAI apps with MLflow](https://docs.databricks.com/aws/en/mlflow3/genai/eval-monitor/)
