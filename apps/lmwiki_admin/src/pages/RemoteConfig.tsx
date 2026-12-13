import { useEffect, useState } from 'react';
import { Alert, App, Button, Card, Input, Space, Typography } from 'antd';
import { api } from '../api';

export default function RemoteConfig() {
  const { message } = App.useApp();
  const [text, setText] = useState('{}');
  const [error, setError] = useState('');

  const load = async () => {
    try {
      const values = await api.remoteConfig.get();
      setText(JSON.stringify(values, null, 2));
      setError('');
    } catch (reason) {
      setError((reason as Error).message);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const save = async () => {
    try {
      const parsed = JSON.parse(text) as Record<string, unknown>;
      const saved = await api.remoteConfig.save(parsed);
      setText(JSON.stringify(saved, null, 2));
      setError('');
      message.success('远程配置已保存');
    } catch (reason) {
      setError(
        reason instanceof SyntaxError
          ? 'JSON 格式不正确'
          : (reason as Error).message,
      );
    }
  };

  return (
    <Card
      title="远程配置"
      extra={
        <Space>
          <Button onClick={() => void load()}>重新读取</Button>
          <Button type="primary" onClick={() => void save()}>
            保存
          </Button>
        </Space>
      }
    >
      <Typography.Paragraph type="secondary">
        只下发开关与文本配置，不下发脚本、可执行代码或任意跳转协议。
        客户端在服务不可用时应继续使用基础阅读能力。
      </Typography.Paragraph>
      {error && (
        <Alert type="error" showIcon message={error} style={{ marginBottom: 12 }} />
      )}
      <Input.TextArea
        className="mono"
        rows={18}
        value={text}
        onChange={(event) => setText(event.target.value)}
        spellCheck={false}
      />
    </Card>
  );
}
