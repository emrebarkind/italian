# Paying for Claude with AWS credits (Amazon Bedrock)

Viaggio calls Claude in two places: the Cloud Functions (chat summary and
"translate this line") and the content generator (`tools/content`). By
default both go through **Amazon Bedrock**, so AWS bills the calls and your
AWS credits pay for them. The direct Anthropic API still works as a backup:
set `LLM_PROVIDER=anthropic` (see "Switching back" below).

The models used are **Claude Opus 5.5** (`anthropic.claude-opus-5-5`) and
**Claude Sonnet 5.5** (`anthropic.claude-sonnet-5-5`), in region `us-east-1`.

## 1. Turn on the models

1. Sign in to the AWS console and switch the region (top right) to
   **US East (N. Virginia) us-east-1**.
2. Open **Amazon Bedrock → Model access**
   (https://console.aws.amazon.com/bedrock/home#/modelaccess).
3. Request access to **Claude Opus 5.5** and **Claude Sonnet 5.5**. Fill in
   the short Anthropic use-case form if AWS asks for it. Wait until both show
   "Access granted".
4. Optional, recommended: also enable **Claude Opus 4.8** and **Claude
   Sonnet 5**. When Opus 5.5 or Sonnet 5.5 declines a content request, the
   generator retries once on these. Without them a declined request simply
   stops with a clear message.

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
           "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-opus-5-5",
           "arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-sonnet-5-5"
         ]
       },
       {
         "Sid": "ViaggioClaudeMessagesEndpoint",
         "Effect": "Allow",
         "Action": "bedrock-mantle:CreateInference",
         "Resource": "*"
       }
     ]
   }
   ```

   Name it `viaggio-claude`. Viaggio talks to Bedrock's Messages endpoint
   (`bedrock-mantle`); AWS checks the `bedrock-mantle:CreateInference`
   permission there. The app only ever asks for the two models above. If you
   enabled the optional backup models in step 1, add their two ARNs
   (`anthropic.claude-opus-4-8`, `anthropic.claude-sonnet-5`) to the
   `Resource` list too.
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
`tools/content/runs/*.json`) are estimates at Anthropic's list prices; the
Bedrock price for the same model can differ, and the AWS bill is the real one.

## Switching back to the Anthropic API

- Functions: put `LLM_PROVIDER=anthropic` in `functions/.env` (the only
  place it is read), make sure the `ANTHROPIC_API_KEY` secret is set, and
  redeploy (required: the change does nothing until you do). The AWS secrets are then
  not used.
- Content generator: set `LLM_PROVIDER=anthropic` and `ANTHROPIC_API_KEY` in
  `tools/content/.env`.
