import json
import os
import uuid
from datetime import datetime, timezone

import boto3

TABLE = os.environ.get("INCIDENTS_TABLE", "shopops-incidents")
BUCKET = os.environ.get("REPORTS_BUCKET", "shopops-reports-339712906865")

dynamodb = boto3.resource("dynamodb")
s3 = boto3.client("s3")


def lambda_handler(event, context):
    results = []
    for record in event.get("Records", []):
        raw = record["Sns"]["Message"]
        try:
            alarm = json.loads(raw)
        except ValueError:
            alarm = {"AlarmName": "unknown", "NewStateReason": raw}

        incident_id = str(uuid.uuid4())
        now = datetime.now(timezone.utc).isoformat()
        incident = {
            "id": incident_id,
            "timestamp": now,
            "alarm_name": alarm.get("AlarmName", "unknown"),
            "state": alarm.get("NewStateValue", "UNKNOWN"),
            "reason": alarm.get("NewStateReason", ""),
            "region": alarm.get("Region", ""),
            "source": "cloudwatch-sns",
        }

        dynamodb.Table(TABLE).put_item(Item=incident)

        key = "incidents/{}/{}.json".format(now[:10], incident_id)
        s3.put_object(
            Bucket=BUCKET,
            Key=key,
            Body=json.dumps({"incident": incident, "raw_alarm": alarm}, indent=2),
            ContentType="application/json",
        )
        results.append({"id": incident_id, "s3_key": key})

    return {"status": "ok", "incidents": results}
