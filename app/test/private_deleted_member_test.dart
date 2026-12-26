import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/services/private_message_service.dart';

void main() {
  test('archive marker identifies only the deleted participant', () {
    const chat = PrivateConversation(id:'chat',data:{
      'participantUids':['alice','bob'], 'deletedParticipantUids':['alice'],
    });
    expect(chat.isDeletedMember('alice'),isTrue);
    expect(chat.isDeletedMember('bob'),isFalse);
    expect(chat.isDeletedMember(''),isFalse);
  });
  test('legacy conversations are not marked deleted', () {
    const chat = PrivateConversation(id:'chat',data:{'participantUids':['alice','bob']});
    expect(chat.isDeletedMember('alice'),isFalse);
  });
}
