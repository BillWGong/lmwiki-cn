import { useState } from 'react';
import { App as AntApp, Button, Card, ConfigProvider, Form, Input, Layout, Menu, Space, Typography } from 'antd';
import zhCN from 'antd/locale/zh_CN';
import {
  CloudUploadOutlined,
  DashboardOutlined,
  NotificationOutlined,
  PictureOutlined,
  SettingOutlined,
} from '@ant-design/icons';
import { clearToken, getToken, setToken } from './api';
import Dashboard from './pages/Dashboard';
import Banners from './pages/Banners';
import Announcements from './pages/Announcements';
import Releases from './pages/Releases';
import RemoteConfig from './pages/RemoteConfig';

const { Header, Sider, Content } = Layout;

const items = [
  { key: 'dashboard', icon: <DashboardOutlined />, label: '仪表盘' },
  { key: 'banners', icon: <PictureOutlined />, label: '首页 Banner' },
  { key: 'announcements', icon: <NotificationOutlined />, label: '公告' },
  { key: 'releases', icon: <CloudUploadOutlined />, label: '版本发布' },
  { key: 'config', icon: <SettingOutlined />, label: '远程配置' },
];

export default function App() {
  const [token, setTokenState] = useState(getToken());
  const [page, setPage] = useState('dashboard');

  if (!token) {
    return (
      <ConfigProvider locale={zhCN}>
        <AntApp>
          <div className="login">
            <Card title="LMWiki CN Admin" className="login-card">
              <Typography.Paragraph type="secondary">
                输入服务端环境变量 <span className="mono">LMWIKI_ADMIN_TOKEN</span>{' '}
                对应的管理员令牌。令牌只保存在当前浏览器会话。
              </Typography.Paragraph>
              <Form
                layout="vertical"
                onFinish={(values: { token: string }) => {
                  setToken(values.token.trim());
                  setTokenState(values.token.trim());
                }}
              >
                <Form.Item
                  name="token"
                  label="管理员令牌"
                  rules={[{ required: true, message: '请输入令牌' }]}
                >
                  <Input.Password autoComplete="off" />
                </Form.Item>
                <Button type="primary" htmlType="submit" block>
                  进入后台
                </Button>
              </Form>
            </Card>
          </div>
        </AntApp>
      </ConfigProvider>
    );
  }

  return (
    <ConfigProvider locale={zhCN}>
      <AntApp>
        <Layout style={{ minHeight: '100vh' }}>
          <Sider breakpoint="lg" collapsedWidth="64">
            <div
              style={{
                color: 'white',
                padding: '20px 16px',
                fontWeight: 600,
                letterSpacing: 0.4,
              }}
            >
              LMWiki Admin
            </div>
            <Menu
              theme="dark"
              mode="inline"
              selectedKeys={[page]}
              items={items}
              onClick={(event) => setPage(event.key)}
            />
          </Sider>
          <Layout>
            <Header
              style={{
                background: 'white',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                paddingInline: 24,
              }}
            >
              <Typography.Text strong>
                {items.find((item) => item.key === page)?.label}
              </Typography.Text>
              <Space>
                <Typography.Text type="secondary" className="mono">
                  非官方社区项目 · BillWGong
                </Typography.Text>
                <Button
                  size="small"
                  onClick={() => {
                    clearToken();
                    setTokenState('');
                  }}
                >
                  退出
                </Button>
              </Space>
            </Header>
            <Content style={{ padding: 24 }}>
              {page === 'dashboard' && <Dashboard />}
              {page === 'banners' && <Banners />}
              {page === 'announcements' && <Announcements />}
              {page === 'releases' && <Releases />}
              {page === 'config' && <RemoteConfig />}
            </Content>
          </Layout>
        </Layout>
      </AntApp>
    </ConfigProvider>
  );
}
