# Paying for Claude with AWS credits (Amazon Bedrock)

Viaggio calls Claude in two places: the Cloud Functions (chat summary and
"translate this line") and the content generator (`tools/content`). By
default both go through **Amazon Bedrock**, so AWS bills the calls and your
AWS credits pay for them. The direct Anthropic API still works as a backup:
set `LLM_PROVIDER=anthropic` (see "Switching back" below).

## Which models run

Today **every Claude role runs on Claude Sonnet 4.6**
(`us.anthropic.claude-sonnet-4-6`), in region `us-east-1`. That is the only
current Claude model the AWS account can call: the Claude 5.x models are
enabled but their quota is still 0 (a quota increase is requested).

| Role | Where | Today | Target once the 5.6 quota opens | Switch with |
| --- | --- | --- | --- | --- |
| Post-call summary | functions | `claude-sonnet-4-6` | `claude-sonnet-5-6` | `CLAUDE_MODEL_SUMMARY` in `functions/.env`, then redeploy |
| "Translate this line" | functions | `claude-sonnet-4-6` | `claude-sonnet-5-6` | `CLAUDE_MODEL_TRANSLATE` in `functions/.env`, then redeploy |
| Weekly writing feedback | functions | `claude-sonnet-4-6` | `claude-sonnet-5-6` | `CLAUDE_MODEL_WRITING` in `functions/.env`, then redeploy |
| Lesson draft | tools/content | `claude-sonnet-4-6` | `claude-opus-5-6` | `CLAUDE_MODEL_DRAFT` in `tools/content/.env` |
| Lesson review | tools/content | `claude-sonnet-4-6` | `claude-sonnet-5-6` | `CLAUDE_MODEL_REVIEW` in `tools/content/.env` |

The defaults live in one file per package: `functions/src/llm/models.ts` and
`tools/content/models.ts`. Values are logical ids (`claude-opus-5-6`); the
code adds the Bedrock prefix itself. Before switching, add the new model to
the IAM policy (step 2) and make sure it has a price row
(`functions/src/cost/constants.ts`, `tools/content/cost.ts`; both already
list the 5.6 targets).

### Model ids on Bedrock

Viaggio calls **Bedrock Runtime** (`bedrock-runtime.us-east-1.amazonaws.com`,
InvokeModel) through a **US cross-region inference profile**:
`us.anthropic.<model>`, for example `us.anthropic.claude-sonnet-4-6`.

- The plain id `anthropic.claude-sonnet-4-6` fails: "on-demand throughput
  isn't supported, use an inference profile".
- `global.anthropic.claude-sonnet-4-6` also works, but Viaggio uses the `us.`
  profile so requests stay in US regions.
- The Bedrock "Mantle" endpoint answered "model does not exist" for every
  Claude id on this account, so it is not used.

### API version (technical note)

The Anthropic SDK in use (`@anthropic-ai/sdk` 1.25.0,
`@anthropic-ai/bedrock-sdk` 1.4.2) sends API version `2026-10-21`. Bedrock
accepts that version only for Claude 4.7 and later. For Sonnet 4.6 the code
therefore sends Bedrock's older `anthropic_version: "bedrock-2023-05-31"`,
and switches back to the SDK default automatically for 4.7+ models (so 5.6
needs no code change). See `bedrockApiVersion` in the two `models.ts` files.

## 1. Turn on the models

1. Sign in to the AWS console and switch the region (top right) to
   **US East (N. Virginia) us-east-1**.
2. Open **Amazon Bedrock → Model access**
   (https://console.aws.amazon.com/bedrock/home#/modelaccess) and make sure
   **Claude Sonnet 4.6** shows "Access granted". Fill in the short Anthropic
   use-case form if AWS asks for it.
3. For later: also request **Claude Opus 5.6** and **Claude Sonnet 5.6**.
   Before using Opus 5.6, obtain owner approval for AWS `aws_review` unless
   approved for zero data retention. AWS can retain requests and responses
   for up to 30 days and review flagged traffic manually. See the
   [model card](https://docs.aws.amazon.com/bedrock/latest/userguide/model-card-anthropic-claude-opus-5-6.html).

### Quota for the newest models

New AWS accounts often start at **0 tokens per minute** for the newest Claude
models, even with access granted. Calls then fail with 403 "not available for
this account". To fix it, open **Amazon Bedrock → Labs → Quotas** (in
us-east-1), find the model (e.g. Claude Sonnet 5.6, Claude Opus 5.6), pick the
**Geo cross-region** row (the `us.` inference profile Viaggio uses) and
request an increase. When AWS approves it, switch the roles as in the table
above.

### When Claude declines a request

If Claude declines a request (a "refusal"), the content generator stops with
a clear message and writes nothing; the functions skip the summary or the
translation. There is no automatic retry on another model on Bedrock while
only Sonnet 4.6 is callable.

## 2. Create a user with only the permission it needs

1. Open **IAM → Policies → Create policy → JSON** and paste:

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Sid": "ViaggioClaudeOnBedrock",
         "Effect": "Allow",
         "Action": [
           "bedrock:InvokeModel",
           "bedrock:InvokeModelWithResponseStream"
         ],
         "Resource": [
           "arn:aws:bedrock:us-east-1:123456789012:inference-profile/us.anthropic.claude-sonnet-4-6",
           "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-sonnet-4-6",
           "arn:aws:bedrock:us-east-2::foundation-model/anthropic.claude-sonnet-4-6",
           "arn:aws:bedrock:us-west-2::foundation-model/anthropic.claude-sonnet-4-6"
         ]
       }
     ]
   }
   ```

   Replace `123456789012` with your AWS account ID. Name the policy
   `viaggio-claude`. Bedrock Runtime uses US inference profiles from
   `us-east-1` and needs access to each destination foundation model.
   When you switch to the 5.6 models, add the same four lines for
   `claude-sonnet-5-6` and `claude-opus-5-6`.
2. Open **IAM → Users → Create user**, name it `viaggio-claude`, no console
   access. On the permissions page choose **Attach policies directly** and
   tick `viaggio-claude`.
3. Open the new user → **Security credentials → Create access key** → "Application
   running outside AWS". Copy the **Access key ID** and **Secret access key**.
   AWS shows the secret only once. Never paste it into chat, email or git.

## 3. Put the key where Viaggio reads it

Cloud Functions (run in the repo folder):

```sh
firebase functions:secrets:set AWS_ACCESS_KEY_ID
firebase functions:secrets:set AWS_SECRET_ACCESS_KEY
```

Each command asks you to paste the value. Then copy
`functions/.env.example` to `functions/.env` (it holds no secrets, only
`LLM_PROVIDER=bedrock` and `AWS_REGION=us-east-1`) and redeploy:
`firebase deploy --only functions`.

`functions/.env` (or `functions/.env.<project-id>`) is the only supported
place to set `LLM_PROVIDER`. It decides which keys the functions are given at
deploy time, so **any change to it needs a redeploy** to take effect.

Content generator: copy `tools/content/.env.example` to `tools/content/.env`
(if you have not yet) and fill in:

```
LLM_PROVIDER=bedrock
AWS_REGION=us-east-1
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
```

## 4. Check that the credits pay

After the first few calls, open **Billing and Cost Management → Credits**
(https://console.aws.amazon.com/billing/home#/credits). The "Amount used"
of your credit should grow, and **Bills** should show Bedrock charges covered
by the credit. The cost numbers inside Viaggio (the functions cost ledger and
`tools/content/runs/*.json`) are estimates at Anthropic's list prices
(Sonnet 4.6: $3 input / $15 output per million tokens); the
Bedrock price for the same model can differ, and the AWS bill is the real one.

## Switching back to the Anthropic API

- Functions: put `LLM_PROVIDER=anthropic` in `functions/.env` (the only
  place it is read), make sure the `ANTHROPIC_API_KEY` secret is set, and
  redeploy (required: the change does nothing until you do). The AWS secrets are then
  not used.
- Content generator: set `LLM_PROVIDER=anthropic` and `ANTHROPIC_API_KEY` in
  `tools/content/.env`.
