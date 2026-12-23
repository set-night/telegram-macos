import TelegramCore
public protocol AccountContextProtocol: AnyObject { var account: Account { get }; var engine: TelegramEngine { get } }
