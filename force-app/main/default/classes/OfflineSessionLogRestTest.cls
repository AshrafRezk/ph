@IsTest
private class OfflineSessionLogRestTest {
  private static OfflineSessionLogRest.Event event(String key) {
    OfflineSessionLogRest.Event ev = new OfflineSessionLogRest.Event();
    ev.happenedAt = '2026-12-01T08:30:00.000Z';
    ev.reason = 'INVALID_SESSION_ID';
    ev.clientKey = key;
    return ev;
  }

  @IsTest
  static void savesEventForRunningUser() {
    Integer saved = OfflineSessionLogRest.record(new List<OfflineSessionLogRest.Event>{ event('k1') });
    System.assertEquals(1, saved);
    Offline_Sync_Failure__c row = [
      SELECT Action_Type__c, User__c, Reason__c, Happened_At__c
      FROM Offline_Sync_Failure__c
    ];
    System.assertEquals('SESSION_EXPIRED', row.Action_Type__c);
    System.assertEquals(UserInfo.getUserId(), row.User__c);
    System.assertEquals('INVALID_SESSION_ID', row.Reason__c);
    System.assertEquals(Datetime.newInstanceGmt(2026, 12, 1, 8, 30, 0), row.Happened_At__c);
  }

  @IsTest
  static void retryDoesNotDuplicate() {
    OfflineSessionLogRest.record(new List<OfflineSessionLogRest.Event>{ event('k1') });
    Integer again = OfflineSessionLogRest.record(
      new List<OfflineSessionLogRest.Event>{ event('k1'), event('k1'), event('k2') }
    );
    System.assertEquals(1, again);
    System.assertEquals(2, [SELECT COUNT() FROM Offline_Sync_Failure__c]);
  }

  @IsTest
  static void emptyInputSavesNothing() {
    System.assertEquals(0, OfflineSessionLogRest.record(null));
    System.assertEquals(0, OfflineSessionLogRest.record(new List<OfflineSessionLogRest.Event>()));
  }

  private static RestResponse post(String body) {
    RestRequest req = new RestRequest();
    req.requestUri = '/services/apexrest/session-log/v1';
    req.httpMethod = 'POST';
    req.requestBody = Blob.valueOf(body);
    RestContext.request = req;
    RestContext.response = new RestResponse();
    OfflineSessionLogRest.doPost();
    return RestContext.response;
  }

  @IsTest
  static void endpointSavesAndTruncatesLongReason() {
    String longReason = 'x'.repeat(1500);
    RestResponse res = post(
      '{"events":[{"clientKey":"k9","happenedAt":"2026-12-01T08:30:00.000Z","reason":"' + longReason + '"}]}'
    );
    System.assertEquals(200, res.statusCode);
    System.assertEquals(1000, [SELECT Reason__c FROM Offline_Sync_Failure__c].Reason__c.length());
  }

  @IsTest
  static void endpointToleratesBadTimeAndBadJson() {
    RestResponse ok = post('{"events":[{"clientKey":"k8","happenedAt":"not a date"}]}');
    System.assertEquals(200, ok.statusCode);
    System.assertNotEquals(null, [SELECT Happened_At__c FROM Offline_Sync_Failure__c].Happened_At__c);
    RestResponse bad = post('{not json');
    System.assertEquals(400, bad.statusCode);
  }
}
