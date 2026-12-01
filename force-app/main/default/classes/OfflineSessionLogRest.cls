/**
 * Records that the offline PWA session expired on a device.
 * The device queues the event while signed out and posts it after the next login,
 * so the running user is the user who signed back in.
 */
@RestResource(urlMapping='/session-log/v1/*')
global without sharing class OfflineSessionLogRest {
  public static final String ACTION_TYPE = 'SESSION_EXPIRED';

  global class Event {
    public String happenedAt;
    public String reason;
    public String clientKey;
  }

  global class Request {
    public List<Event> events;
  }

  @HttpPost
  global static void doPost() {
    RestResponse res = RestContext.response;
    res.addHeader('Content-Type', 'application/json');
    try {
      String body = RestContext.request.requestBody == null
        ? '{}'
        : RestContext.request.requestBody.toString();
      Request parsed = (Request) JSON.deserialize(body, Request.class);
      Integer saved = record(parsed == null ? null : parsed.events);
      res.statusCode = 200;
      res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{ 'saved' => saved }));
    } catch (Exception e) {
      res.statusCode = 400;
      res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{ 'message' => e.getMessage() }));
    }
  }

  public static Integer record(List<Event> events) {
    if (events == null || events.isEmpty()) {
      return 0;
    }
    Set<String> keys = new Set<String>();
    for (Event ev : events) {
      if (ev != null && String.isNotBlank(ev.clientKey)) {
        keys.add(ev.clientKey.left(255));
      }
    }
    Set<String> existing = new Set<String>();
    if (!keys.isEmpty()) {
      for (Offline_Sync_Failure__c f : [
        SELECT Client_Key__c
        FROM Offline_Sync_Failure__c
        WHERE Action_Type__c = :ACTION_TYPE AND Client_Key__c IN :keys AND User__c = :UserInfo.getUserId()
      ]) {
        existing.add(f.Client_Key__c);
      }
    }
    List<Offline_Sync_Failure__c> rows = new List<Offline_Sync_Failure__c>();
    for (Event ev : events) {
      if (ev == null) {
        continue;
      }
      String key = String.isBlank(ev.clientKey) ? null : ev.clientKey.left(255);
      if (key != null && existing.contains(key)) {
        continue; // device retried an event we already saved
      }
      if (key != null) {
        existing.add(key);
      }
      rows.add(
        new Offline_Sync_Failure__c(
          Action_Type__c = ACTION_TYPE,
          Client_Key__c = key,
          Reason__c = String.isBlank(ev.reason) ? 'Session expired' : ev.reason.left(1000),
          User__c = UserInfo.getUserId(),
          Happened_At__c = parseTime(ev.happenedAt)
        )
      );
    }
    if (!rows.isEmpty()) {
      insert rows;
    }
    return rows.size();
  }

  private static Datetime parseTime(String iso) {
    try {
      if (String.isNotBlank(iso)) {
        return (Datetime) JSON.deserialize('"' + iso + '"', Datetime.class);
      }
    } catch (Exception e) {
      // fall through to now
    }
    return System.now();
  }
}
